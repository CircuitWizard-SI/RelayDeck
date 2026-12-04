import 'dart:convert';

const _strategyTypes = {'urltest', 'selector', 'balancer'};
const _nonProxyTypes = {'direct', 'block', 'dns', 'custom', 'hinvalid', ..._strategyTypes};

const speedTestCompatibilityError = 'relaydeck-speed-test';

enum SpeedTestCompatibilityFailure {
  noProxy,
  noProxyDefault,
  dependentRoute,
  revalidation;

  String get code => '$speedTestCompatibilityError:$name';
}

/// Cleans the core's normalized subscription, regardless of its original format.
({String? content, SpeedTestCompatibilityFailure? failure}) repairEmptySpeedTestGroups(String content) {
  final config = jsonDecode(content);
  if (config is! Map<String, dynamic> || config['outbounds'] is! List) return (content: content, failure: null);
  final outbounds = (config['outbounds'] as List).whereType<Map<String, dynamic>>().toList();
  final empty = outbounds
      .where(
        (outbound) =>
            outbound['type'] == 'urltest' &&
            (outbound['outbounds'] == null || outbound['outbounds'] is List && (outbound['outbounds'] as List).isEmpty),
      )
      .toSet();
  if (empty.isEmpty) return (content: content, failure: null);
  final removedTags = <String>{};
  final selectorsWithRemovedDefaults = <Map<String, dynamic>>{};
  void recordRemovedTags(Iterable<Map<String, dynamic>> groups) {
    removedTags.addAll(groups.map((group) => group['tag']).whereType<String>().where((tag) => tag.isNotEmpty));
  }

  recordRemovedTags(empty);
  // A selector (or another test) can itself become empty after its only member is removed.
  while (true) {
    final newlyEmpty = <Map<String, dynamic>>[];
    for (final group in outbounds) {
      if (empty.contains(group) || !_strategyTypes.contains(group['type'])) continue;
      final members = group['outbounds'];
      if (members is! List || !members.any(removedTags.contains)) continue;
      final remaining = members.where((member) => !removedTags.contains(member)).toList();
      if (remaining.isEmpty) {
        newlyEmpty.add(group);
      } else {
        final selected = group['default'];
        if (group['type'] == 'selector' &&
            (removedTags.contains(selected) ||
                (selected == null || selected == '') && removedTags.contains(members.first))) {
          selectorsWithRemovedDefaults.add(group);
        }
        group['outbounds'] = remaining;
      }
    }
    if (newlyEmpty.isEmpty) break;
    empty.addAll(newlyEmpty);
    recordRemovedTags(newlyEmpty);
  }

  final retained = (config['outbounds'] as List).where((outbound) => !empty.contains(outbound)).toList();
  final endpoints = config['endpoints'];
  bool isAvailableProxy(Map<String, dynamic> outbound) {
    final tag = outbound['tag'];
    return tag is String &&
        tag.isNotEmpty &&
        !tag.contains('§hide§') &&
        !{'direct', 'bypass', 'block'}.contains(tag) &&
        outbound['type'] is String &&
        !_nonProxyTypes.contains(outbound['type']);
  }

  final proxyTags = {
    ...retained.whereType<Map<String, dynamic>>().where(isAvailableProxy).map((outbound) => outbound['tag']),
    if (endpoints is List)
      ...endpoints.whereType<Map<String, dynamic>>().where(isAvailableProxy).map((endpoint) => endpoint['tag']),
  };
  if (proxyTags.isEmpty) return (content: null, failure: SpeedTestCompatibilityFailure.noProxy);
  selectorsWithRemovedDefaults.removeAll(empty);
  if (selectorsWithRemovedDefaults.isNotEmpty) {
    // Resolve from the real nodes outward. A replacement must be an existing
    // member with a proxy path, including through already resolved groups.
    bool foundProxyGroup;
    do {
      foundProxyGroup = false;
      for (final group in outbounds) {
        final tag = group['tag'];
        final members = group['outbounds'];
        if (empty.contains(group) || tag is! String || tag.isEmpty || proxyTags.contains(tag)) continue;
        if (members is! List || members.isEmpty || !_strategyTypes.contains(group['type'])) continue;
        if (selectorsWithRemovedDefaults.contains(group)) {
          final replacement = members.where(proxyTags.contains).firstOrNull;
          if (replacement == null) continue;
          group['default'] = replacement;
          selectorsWithRemovedDefaults.remove(group);
        } else if (group['type'] == 'selector') {
          final selected = group['default'];
          final effective = selected == null || selected == '' ? members.first : selected;
          if (!members.contains(effective) || !proxyTags.contains(effective)) continue;
        } else if (!members.every(proxyTags.contains)) {
          continue;
        }
        proxyTags.add(tag);
        foundProxyGroup = true;
      }
    } while (foundProxyGroup && selectorsWithRemovedDefaults.isNotEmpty);
    if (selectorsWithRemovedDefaults.isNotEmpty) {
      return (content: null, failure: SpeedTestCompatibilityFailure.noProxyDefault);
    }
  }
  config['outbounds'] = retained;
  // Replacing a dialer detour or a route rule would change where traffic goes.
  if (_referencesRemovedTag(config, removedTags)) {
    return (content: null, failure: SpeedTestCompatibilityFailure.dependentRoute);
  }
  return (content: jsonEncode(config), failure: null);
}

bool _referencesRemovedTag(Object? value, Set<String> tags) => switch (value) {
  String() => tags.contains(value),
  List() => value.any((child) => _referencesRemovedTag(child, tags)),
  Map() => value.values.any((child) => _referencesRemovedTag(child, tags)),
  _ => false,
};
