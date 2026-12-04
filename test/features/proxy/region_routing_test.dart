import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/profile/data/profile_repository.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/model/profile_failure.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/data/proxy_repository.dart';
import 'package:hiddify/features/proxy/keep_top/keep_top.dart';
import 'package:hiddify/features/proxy/model/proxy_failure.dart';
import 'package:hiddify/features/proxy/region/region_routing.dart';
import 'package:hiddify/hiddifycore/generated/google/protobuf/timestamp.pb.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Active extends ActiveProfile {
  _Active(this.store);
  final _Profiles store;

  @override
  Stream<ProfileEntity?> build() async* {
    yield store.profile;
    yield* store.changes.stream;
  }
}

class _Profiles extends Fake implements ProfileRepository {
  final changes = StreamController<ProfileEntity>.broadcast();
  ProfileEntity profile = ProfileEntity.local(id: 'test', active: true, name: 'Test', lastUpdate: DateTime(2026));

  @override
  TaskEither<ProfileFailure, ProfileEntity?> getById(String id) => TaskEither.right(profile);

  @override
  TaskEither<ProfileFailure, Unit> setUserOverride(String id, UserOverride userOverride) => TaskEither(() async {
    profile = profile.copyWith(userOverride: userOverride);
    changes.add(profile);
    return right(unit);
  });
}

class _Connection extends ConnectionNotifier {
  _Connection(this.states);
  final Stream<ConnectionStatus> states;

  @override
  Stream<ConnectionStatus> build() => states;

  final reloads = <List<String>>[];

  @override
  Future<void> reconnect(ProfileEntity? profile) async {
    reloads.add(profile?.regionCountries ?? []);
  }
}

class _Core extends Fake implements HiddifyCoreService {
  final _snapshots = StreamController<List<OutboundGroup>>.broadcast();
  final selections = <String>[];
  String selected = 'HK outside';
  int generation = 1;
  int a = 12;
  int b = 50;
  bool stale = false;
  bool hold = false;
  int requests = 0;

  List<OutboundGroup> get snapshot => [
    OutboundGroup(
      tag: 'select',
      selectable: true,
      selected: selected,
      items: [
        for (final (tag, delay) in [('JP first', a), ('JP second', b), ('HK outside', 1)])
          OutboundInfo(
            tag: tag,
            type: 'socks',
            urlTestDelay: delay,
            status: Status.READY,
            urlTestTime: Timestamp.fromDateTime(DateTime.utc(2026).add(Duration(seconds: generation))),
          ),
      ],
    ),
  ];

  void finish() {
    if (!stale) generation++;
    _snapshots.add(snapshot);
  }

  @override
  Stream<List<OutboundGroup>> watchStrategyGroups() => Stream.multi((controller) {
    controller.add(snapshot);
    final sub = _snapshots.stream.listen(controller.add);
    controller.onCancel = sub.cancel;
  });
}

class _Repository extends Fake implements ProxyRepository {
  _Repository(this.core);
  final _Core core;

  @override
  TaskEither<ProxyFailure, Unit> urlTestProxies(List<String> tags) => TaskEither(() async {
    expectSync(tags, unorderedEquals(['JP first', 'JP second']));
    core.requests++;
    if (!core.hold) Timer.run(core.finish);
    return right(unit);
  });

  @override
  TaskEither<ProxyFailure, Unit> selectProxy(String groupTag, String outboundTag) => TaskEither(() async {
    expectSync(groupTag, 'select');
    core.selected = outboundTag;
    core.selections.add(outboundTag);
    return right(unit);
  });
}

Future<void> settleRound(WidgetTester tester) async {
  // Flush the fake core stream, each selection RPC, and stream cancellation.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

void main() {
  testWidgets('keeps a healthy node, confirms degradation, and ignores stale results', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final connection = StreamController<ConnectionStatus>();
    final core = _Core();
    final profiles = _Profiles()
      ..profile = _Profiles().profile.copyWith(userOverride: const UserOverride(keepTopCountries: ['JP']));
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith((_) => SharedPreferences.getInstance()),
        connectionNotifierProvider.overrideWith(() => _Connection(connection.stream)),
        activeProfileProvider.overrideWith(() => _Active(profiles)),
        proxyRepositoryProvider.overrideWith((_) => _Repository(core)),
        hiddifyCoreServiceProvider.overrideWith((_) => core),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await connection.close();
      await profiles.changes.close();
      await core._snapshots.close();
    });

    container.listen(regionRoutingProvider, (_, _) {});
    connection.add(const ConnectionStatus.connected());
    await settleRound(tester);
    expect(
      core.selections,
      ['JP first'],
      reason:
          'requests=${core.requests} routing=${container.read(regionRoutingProvider)} '
          'connection=${container.read(connectionNotifierProvider)} profile=${container.read(activeProfileProvider)} '
          'prefs=${container.read(sharedPreferencesProvider)}',
    );
    expect(
      container.read(regionRoutingProvider).node,
      'JP first',
      reason: container.read(regionRoutingProvider).toString(),
    );

    core.a = 70;
    core.b = 15;
    await tester.pump(regionRetestInterval);
    await settleRound(tester);
    expect(core.selections, ['JP first']);
    expect(container.read(regionRoutingProvider).node, 'JP first');

    core.a = 1050;
    await tester.pump(regionRetestInterval);
    await settleRound(tester);
    expect(core.selections, ['JP first']);
    await tester.pump(const Duration(seconds: 15));
    await settleRound(tester);
    expect(core.selections, ['JP first', 'JP second']);
    expect(container.read(regionRoutingProvider).node, 'JP second');
    expect(container.read(regionRoutingProvider).switched, 1);

    core.a = 4;
    core.stale = true;
    await tester.pump(regionRetestInterval);
    await settleRound(tester);
    await tester.pump(const Duration(seconds: 36));
    expect(core.selections, ['JP first', 'JP second']);
    expect(container.read(regionRoutingProvider).matched, 0);

    core.stale = false;
    core.hold = true;
    await tester.pump(const Duration(seconds: 16));
    expect(container.read(regionRoutingProvider).testing, isTrue);
    connection.add(const ConnectionStatus.disconnected());
    await settleRound(tester);
    core.finish();
    await tester.pump(regionRetestInterval * 2);
    expect(core.selections, ['JP first', 'JP second']);
    expect(core.requests, 6);
  });

  testWidgets('home and node settings share the policy sent to the core', (tester) async {
    SharedPreferences.setMockInitialValues({'relaydeck_region_test': 'SG'});
    final profiles = _Profiles();
    // Keep the real working filter when an older home preference disagrees with it.
    profiles.profile = profiles.profile.copyWith(userOverride: const UserOverride(keepTopCountries: ['HK']));
    final connection = _Connection(Stream.value(const ConnectionStatus.disconnected()));
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith((_) => SharedPreferences.getInstance()),
        activeProfileProvider.overrideWith(() => _Active(profiles)),
        profileRepositoryProvider.overrideWith((_) async => profiles),
        connectionNotifierProvider.overrideWith(() => connection),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await profiles.changes.close();
    });
    container.listen(regionRoutingProvider, (_, _) {});
    await settleRound(tester);
    expect(container.read(regionRoutingProvider).regions, ['HK']);

    final home = container.read(regionRoutingProvider.notifier);
    final settings = container.read(keepTopNotifierProvider.notifier);
    expect(await home.choose('test', 'JP'), isTrue);
    await settleRound(tester);
    expect(container.read(activeProfileProvider).requireValue!.regionCountries, ['JP']);
    expect(connection.reloads.last, ['JP']);

    await settings.setRegions('test', ['HK', 'SG']);
    await settleRound(tester);
    expect(container.read(regionRoutingProvider).regions, ['HK', 'SG']);
    expect(connection.reloads.last, ['HK', 'SG']);

    await home.clear('test');
    await settleRound(tester);
    expect(container.read(regionRoutingProvider).regions, isEmpty);
    expect(connection.reloads.last, isEmpty);
  });
}
