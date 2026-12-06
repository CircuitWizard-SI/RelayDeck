import 'dart:async';

import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/core/widget/ambient_motion.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/keep_top/keep_top.dart';
import 'package:hiddify/features/proxy/region/region_strategy.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

typedef RegionRoutingState = ({
  List<String> regions,
  bool testing,
  bool failed,
  int? matched,
  int skipped,
  int? fastest,
  int switched,
  String? node,
});

const regionRetestInterval = Duration(minutes: 1);
const regionBackgroundRetestInterval = Duration(minutes: 5);
const _retryInterval = Duration(seconds: 15);

RegionRoutingState _blank(List<String> regions) => (
  regions: regions,
  testing: false,
  failed: false,
  matched: null,
  skipped: 0,
  fastest: null,
  switched: 0,
  node: null,
);

final regionRoutingProvider = NotifierProvider<RegionRouting, RegionRoutingState>(RegionRouting.new);

final profileRegionsProvider = FutureProvider.autoDispose.family<Map<String, int>, String>((ref, profileId) async {
  final profile = await ref.watch(activeProfileProvider.future);
  if (profile?.id != profileId) return const {};
  return {
    for (final (code, count) in await ref.read(keepTopNotifierProvider.notifier).countries(profile!)) code: count,
  };
});

class RegionRouting extends Notifier<RegionRoutingState> with AppLogger {
  int _revision = 0;
  StreamIterator<List<OutboundGroup>>? _events;
  Timer? _timer;
  Future<void>? _round;
  DateTime? _lastFinishedAt;
  bool _selectionPaused = false;
  final _failover = RegionFailover();

  void _cancelPending() {
    _revision++;
    _failover.reset();
    _timer?.cancel();
    _timer = null;
    final events = _events;
    _events = null;
    if (events != null) _close(events);
  }

  void _close(StreamIterator<List<OutboundGroup>> events) {
    unawaited(
      events.cancel().catchError((Object error, StackTrace stack) {
        loggy.warning('Could not close regional test stream', error, stack);
      }),
    );
  }

  String _key(String profileId) => 'relaydeck_region_$profileId';

  void _onVisibilityChanged() {
    if (!appSeen.value || _selectionPaused || state.regions.isEmpty || state.testing) return;
    if (!_isReady(ref.read(connectionNotifierProvider).valueOrNull)) return;
    final last = _lastFinishedAt;
    if (last != null && DateTime.now().difference(last) >= regionRetestInterval) {
      _schedule(Duration.zero);
    }
  }

  @override
  RegionRoutingState build() {
    final profile = ref.watch(
      activeProfileProvider.select((value) {
        final profile = value.valueOrNull;
        return (
          id: profile?.id,
          manual: profile?.keepTags.isNotEmpty ?? false,
          countries: profile?.userOverride?.keepTopCountries?.join(','),
        );
      }),
    );
    _cancelPending();
    appSeen.addListener(_onVisibilityChanged);
    ref.onDispose(() {
      appSeen.removeListener(_onVisibilityChanged);
      _cancelPending();
    });
    final prefs = ref.watch(sharedPreferencesProvider).valueOrNull;
    final regions = List<String>.unmodifiable(
      profile.manual || (profile.countries ?? '').isEmpty ? const <String>[] : profile.countries!.split(','),
    );
    if (profile.id case final id? when prefs != null) {
      if (prefs.getString(_key(id)) case final legacy?) {
        final settings = ref.read(keepTopNotifierProvider.notifier);
        unawaited(
          Future.microtask(() async {
            try {
              if (profile.manual ||
                  profile.countries != null ||
                  !RegExp(r'^[A-Z]{2}$').hasMatch(legacy) ||
                  await settings.setRegions(id, [legacy], migrate: true)) {
                await prefs.remove(_key(id));
              }
            } catch (error, stackTrace) {
              loggy.warning('Could not migrate preferred region', error, stackTrace);
            }
          }),
        );
      }
    }
    ref.listen(connectionNotifierProvider.select((status) => status.valueOrNull), (previous, next) {
      if (_isReady(next) && previous != next) {
        _schedule(Duration.zero);
      } else if (next == null || next is Disconnecting || next is Disconnected || next is HotReloading) {
        _cancelPending();
        state = _blank(state.regions);
      }
    });
    _schedule(Duration.zero);
    return _blank(regions);
  }

  bool _isReady(ConnectionStatus? status) => status is Connected || status is Waiting || status is NoAvailableProxies;

  void _schedule(Duration delay) {
    _timer?.cancel();
    final revision = _revision;
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(_runScheduled(revision));
    });
  }

  Future<void> _runScheduled(int revision) async {
    // Let any selection RPC already sent to the core finish before a new
    // region can start applying its own choices.
    while (_round != null) {
      final pending = _round!;
      await pending;
      if (revision != _revision) return;
      if (identical(_round, pending)) _round = null;
    }
    if (_selectionPaused || revision != _revision || !_isReady(ref.read(connectionNotifierProvider).valueOrNull)) {
      return;
    }
    final regions = state.regions;
    if (regions.isEmpty) return;
    final nextRound = _apply(regions, revision);
    _round = nextRound;
    try {
      await nextRound;
    } finally {
      if (identical(_round, nextRound)) _round = null;
    }
    _lastFinishedAt = DateTime.now();
    // A connection status event may have queued a faster follow-up meanwhile.
    if (revision == _revision && _timer == null && _round == null) {
      final normalInterval = appSeen.value ? regionRetestInterval : regionBackgroundRetestInterval;
      _schedule(
        _failover.confirming || state.failed || state.matched == 0 && state.skipped > 0
            ? _retryInterval
            : normalInterval,
      );
    }
  }

  Future<void> retest() async {
    if (state.regions.isNotEmpty && !state.testing) _schedule(Duration.zero);
  }

  // A user-initiated benchmark gets the selector until its final choice is
  // applied. Let an in-flight regional round finish before taking the snapshot.
  Future<T> withSelectionPaused<T>(Future<T> Function() action) async {
    final revision = _revision;
    _selectionPaused = true;
    try {
      await _round;
      return await action();
    } finally {
      _selectionPaused = false;
      _failover.reset();
      if (state.regions.isNotEmpty && _isReady(ref.read(connectionNotifierProvider).valueOrNull)) {
        _schedule(revision == _revision ? regionRetestInterval : Duration.zero);
      }
    }
  }

  Future<bool> choose(String id, String region) => ref.read(keepTopNotifierProvider.notifier).setRegions(id, [region]);

  Future<bool> chooseMany(String id, List<String> regions) =>
      ref.read(keepTopNotifierProvider.notifier).setRegions(id, regions);

  Future<bool> clear(String id) => ref.read(keepTopNotifierProvider.notifier).setRegions(id, const []);

  Future<void> _apply(List<String> regions, int revision) async {
    state = (
      regions: regions,
      testing: true,
      failed: false,
      matched: state.matched,
      skipped: state.skipped,
      fastest: state.fastest,
      switched: 0,
      node: state.node,
    );
    final repository = ref.read(proxyRepositoryProvider);
    final core = ref.read(hiddifyCoreServiceProvider);
    final events = StreamIterator(core.watchStrategyGroups());
    _events = events;
    var matched = 0;
    var skipped = 0;
    var switched = 0;
    int? fastest;
    String? node;
    final previousNode = state.node;
    var failed = false;
    try {
      if (!await events.moveNext().timeout(const Duration(seconds: 8))) {
        throw StateError('Strategy group stream closed');
      }
      if (revision != _revision) return;
      var groups = events.current;
      final requested = regionTestTargets(groups, regions.toSet());
      final initialTimes = _timesOf(groups, requested);
      final fresh = <String>{};
      if (requested.isNotEmpty) {
        final response = await repository.urlTestProxies(requested.toList()).run().timeout(const Duration(seconds: 8));
        response.fold((failure) => throw failure, (_) {});
        final elapsed = Stopwatch()..start();
        while (fresh.length < requested.length && revision == _revision) {
          final remaining = const Duration(seconds: 35) - elapsed.elapsed;
          if (remaining <= Duration.zero) break;
          try {
            if (!await events.moveNext().timeout(remaining)) break;
          } on TimeoutException {
            break;
          }
          groups = events.current;
          fresh
            ..clear()
            ..addAll(
              _timesOf(
                groups,
                requested,
              ).entries.where((event) => event.value > (initialTimes[event.key] ?? 0)).map((event) => event.key),
            );
        }
      }
      if (revision != _revision) return;
      final plan = planRegionSelections(groups, regions.toSet(), fresh, failover: _failover);
      _failover.finishRound();
      final current = {for (final group in groups.where((group) => group.selectable)) group.tag: group.selected};
      final blocked = <String>{};
      for (final choice in plan) {
        if (revision != _revision) return;
        if (blocked.contains(choice.tag)) {
          blocked.add(choice.group);
          continue;
        }
        if (current[choice.group] != choice.tag) {
          final response = await repository.selectProxy(choice.group, choice.tag).run();
          if (response.isLeft()) {
            loggy.warning('Region selection failed for ${choice.group}: $response');
            blocked.add(choice.group);
            failed = true;
            continue;
          }
          switched++;
        }
        matched++;
        // The first selectable group is the core's primary group. Display its
        // actual leaf rather than a faster node that only serves another rule.
        if (choice.group == current.keys.first) {
          fastest = choice.delay;
          node = choice.node;
        }
      }
      skipped = current.length - matched;
    } catch (error, stackTrace) {
      if (revision == _revision) _failover.reset();
      loggy.warning('Region selection could not finish', error, stackTrace);
      failed = true;
    } finally {
      if (identical(_events, events)) {
        _events = null;
        _close(events);
      }
      if (revision == _revision) {
        state = (
          regions: regions,
          testing: false,
          failed: failed,
          matched: matched,
          skipped: skipped,
          fastest: fastest,
          switched: switched,
          node: node ?? previousNode,
        );
      }
    }
  }
}

Map<String, int> _timesOf(List<OutboundGroup> groups, Set<String> tags) => {
  for (final group in groups)
    for (final item in group.items)
      if (tags.contains(item.tag) && item.hasUrlTestTime())
        item.tag: item.urlTestTime.seconds.toInt() * 1000000000 + item.urlTestTime.nanos,
};
