import 'dart:async';
import 'dart:math' as math;

import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/data/proxy_repository.dart';
import 'package:hiddify/features/proxy/region/region_routing.dart';
import 'package:hiddify/features/proxy/region/region_strategy.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/data/routing_mode.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

const quickPickLimit = 5;
const quickPickBytes = 1 << 20;
const _pingLimit = 32;

typedef QuickPickResult = ({String tag, String name, int delay, int download, int upload});

// Balanced log-space score prioritizing low latency and download speed while still
// rewarding solid upload throughput without letting upload alone outweigh poor ping.
double _score(QuickPickResult result) =>
    math.log(result.download) +
    (result.upload > 0 ? 0.5 * math.log(result.upload) : 0) -
    1.2 * math.log(result.delay);

QuickPickResult? bestQuickPick(Iterable<QuickPickResult> results, String current) {
  final complete = results
      .where((result) => ConnectionConst.isValidDelay(result.delay) && result.download > 0 && result.upload > 0)
      .toList();
  // Fall back to nodes with valid latency and download if no candidate completed upload.
  final ranked = complete.isNotEmpty
      ? complete
      : results.where((result) => ConnectionConst.isValidDelay(result.delay) && result.download > 0).toList();
  ranked.sort((a, b) {
    if (a.tag == b.tag) return 0;
    final difference = _score(b) - _score(a);
    if (difference.abs() > 1e-9) return difference.sign.toInt();
    if (a.tag == current) return -1;
    if (b.tag == current) return 1;
    final delay = a.delay.compareTo(b.delay);
    return delay != 0 ? delay : a.tag.compareTo(b.tag);
  });
  return ranked.firstOrNull;
}

enum QuickPickStage { idle, connecting, latency, download, upload, applying, done, noResult, failed, interrupted }

typedef QuickPickState = ({QuickPickStage stage, int index, int count, QuickPickResult? result});

QuickPickState _progress(QuickPickStage stage, {int index = 0, int count = 0, QuickPickResult? result}) =>
    (stage: stage, index: index, count: count, result: result);

extension QuickPickProgress on QuickPickState {
  bool get running => switch (stage) {
    QuickPickStage.connecting ||
    QuickPickStage.latency ||
    QuickPickStage.download ||
    QuickPickStage.upload ||
    QuickPickStage.applying => true,
    _ => false,
  };
}

final quickPickProvider = NotifierProvider<QuickPick, QuickPickState>(QuickPick.new);

class QuickPick extends Notifier<QuickPickState> with AppLogger {
  _Benchmark? _benchmark;
  bool _invalidated = false;
  bool _running = false;

  @override
  QuickPickState build() {
    void interrupt() {
      if (_running) {
        _invalidated = true;
        _benchmark?.cancel();
      } else {
        state = _progress(QuickPickStage.idle);
      }
    }

    ref.listen(
      activeProfileProvider.select((value) {
        final profile = value.valueOrNull;
        return (profile?.id, profile?.userOverride, profile?.lastUpdate);
      }),
      (_, _) => interrupt(),
    );
    ref.listen(ConfigOptions.routingMode, (_, _) => interrupt());
    ref.listen(ConfigOptions.effectiveLeakProtection, (_, _) => interrupt());
    ref.listen(connectionNotifierProvider.select((value) => value.valueOrNull), (_, next) {
      if (next is Disconnecting || next is HotReloading || next is Disconnected) interrupt();
    });
    ref.onDispose(() {
      _invalidated = true;
      _benchmark?.cancel();
    });
    return _progress(QuickPickStage.idle);
  }

  void cancel() {
    if (!_running) return;
    _invalidated = true;
    _benchmark?.cancel();
    state = _progress(QuickPickStage.interrupted);
  }

  Future<void> run() async {
    final profile = ref.read(activeProfileProvider).valueOrNull;
    final status = ref.read(connectionNotifierProvider).valueOrNull;
    final mode = ref.read(ConfigOptions.routingMode).withProtection(ref.read(ConfigOptions.effectiveLeakProtection));
    if (_running || profile == null || status == null || status.isSwitching || mode == RoutingMode.direct) return;
    _running = true;
    _invalidated = false;
    state = _progress(status.isDisconnected ? QuickPickStage.connecting : QuickPickStage.latency);
    try {
      if (status.isDisconnected) {
        await ref.read(connectionNotifierProvider.notifier).toggleConnection();
      }
      if (_invalidated || ref.read(connectionNotifierProvider).valueOrNull?.isRunning != true) {
        state = _progress(QuickPickStage.interrupted);
        return;
      }
      final regionRouting = ref.read(regionRoutingProvider.notifier);
      await regionRouting.withSelectionPaused(() async {
        if (_invalidated) return;
        final repository = ref.read(proxyRepositoryProvider);
        final regions = ref.read(regionRoutingProvider).regions.toSet();
        final core = ref.read(hiddifyCoreServiceProvider);
        final benchmark = _Benchmark(repository, core.watchStrategyGroups(), regions, (progress) => state = progress);
        _benchmark = benchmark;
        try {
          final best = await benchmark.run();
          state = _progress(
            _invalidated ? QuickPickStage.interrupted : (best == null ? QuickPickStage.noResult : QuickPickStage.done),
            result: _invalidated ? null : best,
          );
        } finally {
          benchmark.cancel();
          _benchmark = null;
        }
      });
      if (_invalidated) state = _progress(QuickPickStage.interrupted);
    } on _SelectionChanged {
      state = _progress(QuickPickStage.interrupted);
    } catch (error, stackTrace) {
      loggy.warning('Quick pick could not finish', error, stackTrace);
      state = _progress(_invalidated ? QuickPickStage.interrupted : QuickPickStage.failed);
    } finally {
      _running = false;
    }
  }
}

class _SelectionChanged implements Exception {}

class _Benchmark {
  _Benchmark(this._repository, Stream<List<OutboundGroup>> stream, this._regions, this._progressChanged)
    : _events = StreamIterator(stream);

  final ProxyRepository _repository;
  final StreamIterator<List<OutboundGroup>> _events;
  final Set<String> _regions;
  final void Function(QuickPickState) _progressChanged;
  bool _cancelled = false;
  Future<bool>? _nextEvent;
  List<OutboundGroup> _groups = const [];

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    unawaited(_events.cancel().catchError((Object _) {}));
  }

  Future<OutboundGroup?> _waitForPrimary() async {
    final elapsed = Stopwatch()..start();
    while (await _next(const Duration(seconds: 8) - elapsed.elapsed)) {
      final group = _groups.firstOrNull;
      if (group?.selectable == true && !group!.keepTopPicking) return group;
      if (group != null && !group.selectable) return null;
    }
    return null;
  }

  Future<bool> _next(Duration remaining) async {
    _ensureCurrent();
    if (remaining <= Duration.zero) return false;
    try {
      final next = await (_nextEvent ??= _events.moveNext()).timeout(remaining);
      _nextEvent = null;
      _ensureCurrent();
      if (!next) throw _SelectionChanged();
      _groups = _events.current;
      return true;
    } on TimeoutException {
      // A timed-out moveNext is still pending; never ask the iterator twice.
      return false;
    }
  }

  void _ensureCurrent() {
    if (_cancelled) throw _SelectionChanged();
  }

  OutboundGroup _currentGroup(OutboundGroup snapshot) {
    final group = _groups.firstOrNull;
    if (group == null || group.tag != snapshot.tag || group.selected != snapshot.selected || group.keepTopPicking) {
      throw _SelectionChanged();
    }
    return group;
  }

  static DateTime? _testedAt(OutboundInfo item) => item.hasUrlTestTime() ? item.urlTestTime.toDateTime() : null;

  List<OutboundInfo> _pickPingPool(List<OutboundInfo> eligible, String selectedTag) {
    if (eligible.length <= _pingLimit) return eligible;
    final picked = <OutboundInfo>[];
    final seen = <String>{};
    void addItem(OutboundInfo item) {
      if (picked.length < _pingLimit && seen.add(item.tag)) picked.add(item);
    }

    final current = eligible.where((item) => item.tag == selectedTag).firstOrNull;
    if (current != null) addItem(current);

    final known = eligible.where((item) => ConnectionConst.isValidDelay(item.sortDelay) && !seen.contains(item.tag)).toList()
      ..sort((a, b) {
        final delay = a.sortDelay.compareTo(b.sortDelay);
        return delay == 0 ? a.tag.compareTo(b.tag) : delay;
      });
    final unknown = eligible.where((item) => !ConnectionConst.isValidDelay(item.sortDelay) && !seen.contains(item.tag)).toList();

    // Reserve part of the pool for round-robin regional coverage of untested nodes.
    final knownBudget = unknown.isEmpty ? _pingLimit : (_pingLimit * 2) ~/ 3;
    for (final item in known.take(knownBudget)) {
      addItem(item);
    }

    if (picked.length < _pingLimit && unknown.isNotEmpty) {
      final byRegion = <String, List<OutboundInfo>>{};
      for (final item in unknown) {
        final key = regionOfOutbound(item) ?? '';
        (byRegion[key] ??= []).add(item);
      }
      final buckets = byRegion.values.toList();
      var round = 0;
      while (picked.length < _pingLimit) {
        var added = false;
        for (final bucket in buckets) {
          if (round < bucket.length) {
            addItem(bucket[round]);
            added = true;
            if (picked.length >= _pingLimit) break;
          }
        }
        if (!added) break;
        round++;
      }
    }

    for (final item in known) {
      addItem(item);
    }
    return picked;
  }

  Future<QuickPickResult?> run() async {
    _progressChanged(_progress(QuickPickStage.latency));
    final snapshot = await _waitForPrimary();
    if (snapshot == null) return null;
    final eligible = snapshot.items
        .where(
          (item) =>
              isRegionalNode(item) && !item.resting && (_regions.isEmpty || _regions.contains(regionOfOutbound(item))),
        )
        .toList();
    int knownDelay(OutboundInfo item) => ConnectionConst.isValidDelay(item.sortDelay) ? item.sortDelay : 1 << 30;
    eligible.sort((a, b) {
      if (a.tag == b.tag) return 0;
      if (a.tag == snapshot.selected) return -1;
      if (b.tag == snapshot.selected) return 1;
      final delay = knownDelay(a).compareTo(knownDelay(b));
      return delay == 0 ? a.tag.compareTo(b.tag) : delay;
    });
    final pool = _pickPingPool(eligible, snapshot.selected);
    final baseline = {for (final item in pool) item.tag: _testedAt(item)};
    if (baseline.isEmpty) return null;

    final ping = await _repository.urlTestProxies(baseline.keys.toList()).run().timeout(const Duration(seconds: 8));
    ping.fold((failure) => throw failure, (_) {});
    final fresh = <String, OutboundInfo>{};
    final time = Stopwatch()..start();
    // If a long queue has not finished, start bandwidth tests once five nodes
    // have freshly answered and the latency phase has had time to sample.
    while (await _next(const Duration(seconds: 30) - time.elapsed)) {
      for (final item in _currentGroup(snapshot).items) {
        if (!baseline.containsKey(item.tag)) continue;
        final timestamp = _testedAt(item);
        final previous = baseline[item.tag];
        if (timestamp != null && (previous == null || timestamp.isAfter(previous))) fresh[item.tag] = item;
      }
      final answered = fresh.values.where(_validPing).length;
      if (fresh.length == baseline.length || answered >= quickPickLimit && time.elapsed >= const Duration(seconds: 5)) {
        break;
      }
    }
    final fastest = fresh.values.where(_validPing).toList()
      ..sort((a, b) {
        final byDelay = a.urlTestDelay.compareTo(b.urlTestDelay);
        return byDelay == 0 ? a.tag.compareTo(b.tag) : byDelay;
      });
    final candidates = fastest.take(quickPickLimit).toList();
    if (fastest.skip(quickPickLimit).where((item) => item.tag == snapshot.selected).firstOrNull case final current?) {
      candidates[candidates.length - 1] = current;
    }
    final results = <QuickPickResult>[];
    for (final (index, item) in candidates.indexed) {
      _progressChanged(_progress(QuickPickStage.download, index: index + 1, count: candidates.length));
      final download = await _measure(snapshot, item.tag, download: true);
      if (download <= 0) continue;
      _progressChanged(_progress(QuickPickStage.upload, index: index + 1, count: candidates.length));
      final upload = await _measure(snapshot, item.tag, download: false);
      results.add((
        tag: item.tag,
        name: item.tagDisplay.isEmpty ? item.tag : item.tagDisplay,
        delay: item.urlTestDelay,
        download: download,
        upload: upload > 0 ? upload : 0,
      ));
    }
    final winner = bestQuickPick(results, snapshot.selected);
    if (winner == null) return null;
    _currentGroup(snapshot);
    _ensureCurrent();
    if (winner.tag != snapshot.selected) {
      _progressChanged(_progress(QuickPickStage.applying));
      final result = await _repository.selectProxy(snapshot.tag, winner.tag).run();
      result.fold((failure) => throw failure, (_) {});
    }
    return winner;
  }

  static bool _validPing(OutboundInfo item) =>
      !item.resting && item.status != Status.FAILED && ConnectionConst.isValidDelay(item.urlTestDelay);

  Future<int> _measure(OutboundGroup snapshot, String tag, {required bool download}) async {
    _ensureCurrent();
    OutboundInfo? current() => _currentGroup(snapshot).items.where((item) => item.tag == tag).firstOrNull;
    ({bool testing, bool cached, int speed}) stats(OutboundInfo node) => download
        ? (testing: node.downloadTesting, cached: node.downloadSpeedCached, speed: node.downloadSpeed.toInt())
        : (testing: node.uploadTesting, cached: node.uploadSpeedCached, speed: node.uploadSpeed.toInt());
    final node = current();
    if (node == null || node.resting || node.downloadTesting || node.uploadTesting) return 0;
    final old = stats(node);
    final request = download ? _repository.downloadTest : _repository.uploadTest;
    try {
      final result = await request(tag, quickPickBytes).run().timeout(const Duration(seconds: 8));
      if (result.isLeft()) return 0;
    } on TimeoutException {
      _ensureCurrent();
      return 0;
    }
    var observedStart = false;
    final time = Stopwatch()..start();
    while (await _next(const Duration(seconds: 42) - time.elapsed)) {
      final measured = current();
      if (measured == null || measured.resting) return 0;
      final next = stats(measured);
      if (next.testing) {
        observedStart = true;
      } else if (!next.cached && next.speed != 0 && (observedStart || next != old)) {
        return next.speed;
      }
    }
    // Skip a single timed-out candidate instead of discarding the rest of the benchmark.
    _ensureCurrent();
    return 0;
  }
}
