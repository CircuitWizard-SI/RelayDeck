import 'dart:convert';

const _strategyTypes = {'urltest', 'selector', 'balancer'};
const _nonProxyTypes = {'direct', 'block', 'dns', 'custom', 'hinvalid', ..._strategyTypes};

/// Cleans the core's normalized subscription, regardless of its original format.
/// Returns null when removal would leave no proxy or break a non-group reference.
String? removeEmptySpeedTestGroups(String content) {
  final config = jsonDecode(content);
  if (config is! Map<String, dynamic> || config['outbounds'] is! List) return content;
  final outbounds = (config['outbounds'] as List).whereType<Map<String, dynamic>>().toList();
  final empty = outbounds
      .where(
        (outbound) =>
            outbound['type'] == 'urltest' &&
            (outbound['outbounds'] == null || outbound['outbounds'] is List && (outbound['outbounds'] as List).isEmpty),
      )
      .toSet();
  if (empty.isEmpty) return content;
  final removedTags = <String>{};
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

  if (!retained.whereType<Map<String, dynamic>>().any(isAvailableProxy) &&
      !(endpoints is List && endpoints.whereType<Map<String, dynamic>>().any(isAvailableProxy))) {
    return null;
  }
  config['outbounds'] = retained;
  // Default members, dialer detours and routing rules outside the group list are
  // deliberately left to the provider. Do not silently reroute a dependent rule.
  if (_referencesRemovedTag(config, removedTags)) return null;
  return jsonEncode(config);
}

bool _referencesRemovedTag(Object? value, Set<String> tags) => switch (value) {
  String() => tags.contains(value),
  List() => value.any((child) => _referencesRemovedTag(child, tags)),
  Map() => value.values.any((child) => _referencesRemovedTag(child, tags)),
  _ => false,
};
