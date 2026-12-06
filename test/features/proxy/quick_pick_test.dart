import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/data/proxy_repository.dart';
import 'package:hiddify/features/proxy/model/proxy_failure.dart';
import 'package:hiddify/features/proxy/quick_pick/quick_pick.dart';
import 'package:hiddify/hiddifycore/generated/google/protobuf/timestamp.pb.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Profile extends ActiveProfile {
  @override
  Stream<ProfileEntity?> build() => Stream.value(
    ProfileEntity.local(
      id: 'fixture',
      active: true,
      name: 'Fixture',
      lastUpdate: DateTime(2026),
      userOverride: const UserOverride(keepTopCountries: ['JP']),
    ),
  );
}

class _Connection extends ConnectionNotifier {
  _Connection(this.disconnected);

  final bool disconnected;
  final states = StreamController<ConnectionStatus>();
  int connects = 0;

  @override
  Stream<ConnectionStatus> build() async* {
    yield disconnected ? const ConnectionStatus.disconnected() : const ConnectionStatus.connected();
    yield* states.stream;
  }

  @override
  Future<void> toggleConnection() async {
    connects++;
    states.add(const ConnectionStatus.connected());
    await Future<void>.delayed(Duration.zero);
  }
}

class _Core extends Fake implements HiddifyCoreService {
  final updates = StreamController<List<OutboundGroup>>.broadcast();
  final results = <(String, bool), int>{};
  String selected = 'JP lowest';
  bool newPing = false;

  List<OutboundGroup> get groups => [
    OutboundGroup(
      tag: 'select',
      selectable: true,
      selected: selected,
      items: [
        for (final (tag, delay) in [('JP lowest', 20), ('JP balanced', 36), ('JP broken', 10), ('HK outside', 8)])
          OutboundInfo(
            tag: tag,
            type: 'socks',
            urlTestTime: Timestamp(seconds: Int64(newPing ? 2 : 1)),
            urlTestDelay: delay,
            downloadSpeed: Int64(results[(tag, true)] ?? 999),
            uploadSpeed: Int64(results[(tag, false)] ?? 999),
            downloadSpeedCached: !results.containsKey((tag, true)),
            uploadSpeedCached: !results.containsKey((tag, false)),
          ),
      ],
    ),
  ];

  @override
  Stream<List<OutboundGroup>> watchStrategyGroups() => Stream.multi((stream) {
    stream.add(groups);
    final subscription = updates.stream.listen(stream.add);
    stream.onCancel = subscription.cancel;
  });
}

class _Repository extends Fake implements ProxyRepository {
  _Repository(this.core, {this.manualSelection = false});

  final _Core core;
  final bool manualSelection;
  final calls = <(String, bool)>[];
  final switches = <String>[];

  @override
  TaskEither<ProxyFailure, Unit> urlTestProxies(List<String> tags) => TaskEither(() async {
    expectSync(tags, unorderedEquals(['JP lowest', 'JP balanced', 'JP broken']));
    core.newPing = true;
    core.updates.add(core.groups);
    return right(unit);
  });

  TaskEither<ProxyFailure, Unit> measure(String tag, int bytes, bool download) => TaskEither(() async {
    expectSync(bytes, download ? quickPickDownloadBytes : quickPickUploadBytes);
    expectSync(tag, startsWith('JP '));
    expectSync(switches, isEmpty);
    calls.add((tag, download));
    if (manualSelection) core.selected = 'HK outside';
    core.results[(tag, download)] = switch (tag) {
      'JP balanced' => download ? 300 : 250,
      'JP broken' => download ? 1000 : -1,
      _ => 100,
    };
    core.updates.add(core.groups);
    return right(unit);
  });

  @override
  TaskEither<ProxyFailure, Unit> uploadTest(String tag, int bytes) => measure(tag, bytes, false);

  @override
  TaskEither<ProxyFailure, Unit> downloadTest(String tag, int bytes) => measure(tag, bytes, true);

  @override
  TaskEither<ProxyFailure, Unit> selectProxy(String groupTag, String outboundTag) => TaskEither(() async {
    expectSync(groupTag, 'select');
    switches.add(outboundTag);
    return right(unit);
  });
}

void main() {
  for (final interrupted in [false, true]) {
    testWidgets(interrupted ? 'a manual switch aborts the benchmark' : 'connects and switches to the complete winner', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final connection = _Connection(!interrupted);
      final core = _Core();
      final repository = _Repository(core, manualSelection: interrupted);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWith((_) => SharedPreferences.getInstance()),
          activeProfileProvider.overrideWith(_Profile.new),
          connectionNotifierProvider.overrideWith(() => connection),
          hiddifyCoreServiceProvider.overrideWith((_) => core),
          proxyRepositoryProvider.overrideWith((_) => repository),
        ],
      );
      addTearDown(() async {
        await connection.states.close();
        await core.updates.close();
      });
      try {
        await container.read(sharedPreferencesProvider.future);
        container.listen(quickPickProvider, (_, _) {});
        await tester.pump();
        final future = container.read(quickPickProvider.notifier).run();
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 5));
        }
        expect(container.read(quickPickProvider).stage, interrupted ? QuickPickStage.interrupted : QuickPickStage.done);
        await future;
        expect(connection.connects, interrupted ? 0 : 1);
        expect(repository.switches, interrupted ? isEmpty : ['JP balanced']);
        if (!interrupted) {
          // Download probes fire in parallel as one batch, followed by the upload batch.
          expect(repository.calls.take(3), unorderedEquals([
            ('JP broken', true),
            ('JP lowest', true),
            ('JP balanced', true),
          ]));
          expect(repository.calls.skip(3), unorderedEquals([
            ('JP broken', false),
            ('JP lowest', false),
            ('JP balanced', false),
          ]));
          expect(container.read(quickPickProvider).result?.download, 300);
        }
      } finally {
        container.dispose();
      }
    });
  }

  testWidgets('skips upload probing when only one candidate completes download', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final connection = _Connection(false);
    final core = _Core();
    final repository = _SingleDownloadRepository(core);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith((_) => SharedPreferences.getInstance()),
        activeProfileProvider.overrideWith(_Profile.new),
        connectionNotifierProvider.overrideWith(() => connection),
        hiddifyCoreServiceProvider.overrideWith((_) => core),
        proxyRepositoryProvider.overrideWith((_) => repository),
      ],
    );
    addTearDown(() async {
      await connection.states.close();
      await core.updates.close();
    });
    try {
      await container.read(sharedPreferencesProvider.future);
      container.listen(quickPickProvider, (_, _) {});
      await tester.pump();
      final future = container.read(quickPickProvider.notifier).run();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 5));
      }
      await future;
      expect(container.read(quickPickProvider).stage, QuickPickStage.done);
      expect(repository.switches, ['JP balanced']);
      expect(repository.calls.where((entry) => !entry.$2), isEmpty);
    } finally {
      container.dispose();
    }
  });

  test('bestQuickPick falls back to download and latency when no node completes upload', () {
    final winner = bestQuickPick(const [
      (tag: 'a', name: 'A', delay: 40, download: 200, upload: 0),
      (tag: 'b', name: 'B', delay: 250, download: 220, upload: 0),
    ], 'b');
    expect(winner?.tag, 'a');
  });
}

class _SingleDownloadRepository extends _Repository {
  _SingleDownloadRepository(super.core);

  @override
  TaskEither<ProxyFailure, Unit> measure(String tag, int bytes, bool download) => TaskEither(() async {
    expectSync(bytes, download ? quickPickDownloadBytes : quickPickUploadBytes);
    calls.add((tag, download));
    core.results[(tag, download)] = tag == 'JP balanced' ? 400 : -1;
    core.updates.add(core.groups);
    return right(unit);
  });
}
