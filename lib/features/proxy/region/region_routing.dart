import 'dart:async';

import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/keep_top/keep_top.dart';
import 'package:hiddify/features/proxy/region/region_strategy.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

typedef RegionRoutingState = ({String? region, bool testing, bool failed, int? matched, int skipped, int? fastest});

RegionRoutingState _blank({String? region, bool testing = false}) =>
    (region: region, testing: testing, failed: false, matched: null, skipped: 0, fastest: null);

final regionRoutingProvider = NotifierProvider<RegionRouting, RegionRoutingState>(RegionRouting.new);

final profileRegionsProvider = FutureProvider.autoDispose.family<Map<String, int>, String>((ref, profileId) async {
  final file = ref.watch(profilePathResolverProvider).file(profileId);
  final proxies = await readProfileProxies(file);
  final counts = <String, int>{};
  for (final proxy in proxies) {
    if (regionOfTag(proxy.tag) case final region?) {
      counts.update(region, (count) => count + 1, ifAbsent: () => 1);
    }
  }
  return counts;
});

class RegionRouting extends Notifier<RegionRoutingState> with AppLogger {
  int _revision = 0;
  String? _profileId;
  StreamIterator<List<OutboundGroup>>? _events;

  void _cancelPending() {
    _revision++;
    final events = _events;
    _events = null;
    if (events != null) unawaited(events.cancel());
  }

  String _key(String profileId) => 'relaydeck_region_$profileId';

  @override
  RegionRoutingState build() {
    final profileId = ref.watch(activeProfileProvider.select((profile) => profile.valueOrNull?.id));
    _profileId = profileId;
    _cancelPending();
    ref.onDispose(_cancelPending);
    final prefs = ref.watch(sharedPreferencesProvider).valueOrNull;
    final region = profileId == null ? null : prefs?.getString(_key(profileId));
    ref.listen(connectionNotifierProvider.select((status) => status.valueOrNull), (previous, next) {
      if (_isReady(next) && !_isReady(previous)) {
        _schedule();
      } else if (next == null || next is Disconnecting || next is Disconnected || next is HotReloading) {
        _cancelPending();
        state = _blank(region: state.region);
      }
    });
    _schedule();
    return _blank(region: region);
  }

  bool _isReady(ConnectionStatus? status) => status is Connected || status is Waiting || status is NoAvailableProxies;

  void _schedule() {
    final revision = _revision;
    scheduleMicrotask(() {
      if (revision != _revision) return;
      if (state.region case final region? when !state.testing && state.matched == null) {
        unawaited(_apply(region));
      }
    });
  }

  Future<void> choose(String region) async {
    final id = _profileId;
    if (id == null || state.testing) return;
    state = _blank(region: region);
    await ref.read(sharedPreferencesProvider).requireValue.setString(_key(id), region);
    if (id == _profileId && state.region == region && !state.testing) await _apply(region);
  }

  Future<void> clear() async {
    final id = _profileId;
    if (id == null || state.testing) return;
    _cancelPending();
    state = _blank();
    await ref.read(sharedPreferencesProvider).requireValue.remove(_key(id));
  }

  Future<void> _apply(String region) async {
    if (!_isReady(ref.read(connectionNotifierProvider).valueOrNull)) return;
    final revision = ++_revision;
    state = _blank(region: region, testing: true);
    final repository = ref.read(proxyRepositoryProvider);
    final core = ref.read(hiddifyCoreServiceProvider);
    final events = StreamIterator(core.watchStrategyGroups());
    _events = events;
    var matched = 0;
    var skipped = 0;
    int? fastest;
    var failed = false;
    try {
      if (!await events.moveNext().timeout(const Duration(seconds: 8)) || revision != _revision) return;
      var groups = events.current;
      final requested = regionTestTargets(groups, region);
      final initialTimes = _timesOf(groups, requested);
      final fresh = <String>{};
      if (requested.isNotEmpty) {
        final response = await repository.urlTestProxies(requested.toList()).run().timeout(const Duration(seconds: 8));
        response.fold((failure) => throw failure, (_) {});
        final deadline = DateTime.now().add(const Duration(seconds: 35));
        while (fresh.length < requested.length && revision == _revision) {
          final remaining = deadline.difference(DateTime.now());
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
      final plan = planRegionSelections(groups, region, fresh);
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
        }
        matched++;
        if (fastest == null || choice.delay < fastest) fastest = choice.delay;
      }
      skipped = current.length - matched;
    } catch (error, stackTrace) {
      loggy.warning('Region selection could not finish', error, stackTrace);
      failed = true;
    } finally {
      if (identical(_events, events)) _events = null;
      await events.cancel();
      if (revision == _revision) {
        state = (region: region, testing: false, failed: failed, matched: matched, skipped: skipped, fastest: fastest);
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
