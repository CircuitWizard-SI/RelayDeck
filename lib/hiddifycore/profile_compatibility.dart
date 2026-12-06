import 'dart:convert';

import 'package:yaml/yaml.dart';

const _strategyTypes = {'urltest', 'selector', 'balancer'};
const _nonProxyTypes = {'direct', 'block', 'dns', 'custom', 'hinvalid', ..._strategyTypes};
const _clashSpeedTestTypes = {'url-test', 'urltest', 'fallback', 'load-balance'};
const _clashGroupTypes = {..._clashSpeedTestTypes, 'select', 'relay'};
const _clashBuiltinTargets = {'DIRECT', 'REJECT', 'REJECT-DROP', 'PASS', 'COMPATIBLE', 'GLOBAL'};
const _clashRuleTrailingFlags = {'no-resolve', 'src', 'raw'};

const speedTestCompatibilityError = 'relaydeck-speed-test';

final _missingUrlTestTagPattern = RegExp(r'outbound/urltest\[([^\r\n\]]*)\]:\s*missing tags');

enum SpeedTestCompatibilityFailure {
  noProxy,
  noProxyDefault,
  dependentRoute,
  revalidation;

  String get code => '$speedTestCompatibilityError:$name';
}

/// Extracts the group tag from a sing-box `outbound/urltest[TAG]: missing tags` error.
String? extractMissingUrlTestTag(String? errorMessage) {
  if (errorMessage == null) return null;
  return _missingUrlTestTagPattern.firstMatch(errorMessage)?.group(1);
}

bool isMissingUrlTestTagsError(String? errorMessage) =>
    errorMessage != null && _missingUrlTestTagPattern.hasMatch(errorMessage);

String _stripBom(String content) => content.startsWith('\uFEFF') ? content.substring(1) : content;

String? _tryDecodeBase64Text(String content) {
  final compact = content.replaceAll(RegExp(r'\s+'), '');
  if (compact.length < 16 || !RegExp(r'^[A-Za-z0-9+/=_-]+$').hasMatch(compact)) return null;
  try {
    final normalized = base64.normalize(compact.replaceAll('-', '+').replaceAll('_', '/'));
    final decoded = utf8.decode(base64Decode(normalized));
    final trimmed = _stripBom(decoded).trimLeft();
    if (trimmed.startsWith('{') || trimmed.contains('proxies:') || trimmed.contains('proxy-groups:')) {
      return decoded;
    }
  } catch (_) {
    // Not a base64-encoded JSON/YAML subscription.
  }
  return null;
}

/// Repairs empty or broken speed-test groups in raw subscriptions (sing-box JSON,
/// Clash/Mihomo YAML, or base64-wrapped variants) before or after core parsing.
({String? content, SpeedTestCompatibilityFailure? failure}) repairRawSubscription(
  String content, {
  Set<String> extraRemovedTags = const {},
}) {
  final stripped = _stripBom(content);
  final trimmed = stripped.trimLeft();
  if (trimmed.startsWith('{')) {
    final repaired = repairEmptySpeedTestGroups(stripped, extraRemovedTags: extraRemovedTags);
    return repaired.content == stripped ? (content: content, failure: null) : repaired;
  }
  final clash = repairClashSubscription(stripped, extraRemovedTags: extraRemovedTags);
  if (clash.failure != null || clash.content != stripped) return clash;

  final decoded = _tryDecodeBase64Text(stripped);
  if (decoded != null) {
    final innerTrimmed = _stripBom(decoded).trimLeft();
    if (innerTrimmed.startsWith('{')) {
      final repaired = repairEmptySpeedTestGroups(_stripBom(decoded), extraRemovedTags: extraRemovedTags);
      if (repaired.failure != null || repaired.content != _stripBom(decoded)) return repaired;
    } else {
      final repaired = repairClashSubscription(_stripBom(decoded), extraRemovedTags: extraRemovedTags);
      if (repaired.failure != null || repaired.content != _stripBom(decoded)) return repaired;
    }
  }
  return (content: content, failure: null);
}

/// Cleans sing-box JSON (either raw or normalized by the core) when speed-test groups are empty.
({String? content, SpeedTestCompatibilityFailure? failure}) repairEmptySpeedTestGroups(
  String content, {
  Set<String> extraRemovedTags = const {},
}) {
  final stripped = _stripBom(content);
  final Object? config;
  try {
    config = jsonDecode(stripped);
  } on FormatException {
    return (content: content, failure: null);
  }
  if (config is! Map<String, dynamic> || config['outbounds'] is! List) return (content: content, failure: null);
  final outbounds = (config['outbounds'] as List).whereType<Map<String, dynamic>>().toList();
  final endpoints = config['endpoints'];

  final knownTags = <String>{
    for (final outbound in outbounds)
      if (outbound['tag'] is String && (outbound['tag'] as String).isNotEmpty) outbound['tag'] as String,
    if (endpoints is List)
      for (final endpoint in endpoints.whereType<Map<String, dynamic>>())
        if (endpoint['tag'] is String && (endpoint['tag'] as String).isNotEmpty) endpoint['tag'] as String,
  };

  final empty = <Map<String, dynamic>>{};
  final removedTags = <String>{};
  final selectorsWithRemovedDefaults = <Map<String, dynamic>>{};
  var modified = false;

  void recordRemovedTags(Iterable<Map<String, dynamic>> groups) {
    removedTags.addAll(groups.map((group) => group['tag']).whereType<String>().where((tag) => tag.isNotEmpty));
  }

  for (final outbound in outbounds) {
    final type = outbound['type'];
    final tag = outbound['tag'];
    final forced = tag is String && extraRemovedTags.contains(tag) && _strategyTypes.contains(type);
    if (forced) {
      empty.add(outbound);
      continue;
    }
    if (type == 'urltest') {
      final members = outbound['outbounds'];
      if (members == null ||
          (members is List &&
              members.where((member) => member is String && knownTags.contains(member)).isEmpty)) {
        empty.add(outbound);
      }
    }
  }

  // Also trim dangling member references in strategy groups (e.g. a template referencing a missing node).
  for (final group in outbounds) {
    if (empty.contains(group) || !_strategyTypes.contains(group['type'])) continue;
    final members = group['outbounds'];
    if (members is! List) continue;
    final existing = members.where((member) => member is String && knownTags.contains(member)).toList();
    if (existing.length == members.length) continue;
    modified = true;
    if (existing.isEmpty) {
      empty.add(group);
    } else {
      final selected = group['default'];
      if (group['type'] == 'selector' &&
          ((selected is String && selected.isNotEmpty && !knownTags.contains(selected)) ||
              ((selected == null || selected == '') && !existing.contains(members.first)))) {
        selectorsWithRemovedDefaults.add(group);
      }
      group['outbounds'] = existing;
    }
  }

  if (empty.isEmpty && !modified) return (content: content, failure: null);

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
    ...retained.whereType<Map<String, dynamic>>().where(isAvailableProxy).map((outbound) => outbound['tag'] as String),
    if (endpoints is List)
      ...endpoints.whereType<Map<String, dynamic>>().where(isAvailableProxy).map((endpoint) => endpoint['tag'] as String),
  };
  if (proxyTags.isEmpty) return (content: null, failure: SpeedTestCompatibilityFailure.noProxy);
  selectorsWithRemovedDefaults.removeAll(empty);

  // Resolve from the real nodes outward so we know every valid proxy group and can
  // safely replace removed selector defaults and route rule targets.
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
  } while (foundProxyGroup);

  if (selectorsWithRemovedDefaults.isNotEmpty) {
    return (content: null, failure: SpeedTestCompatibilityFailure.noProxyDefault);
  }

  config['outbounds'] = retained;

  // Safely redirect route rules / route.final referencing a removed empty speed-test group
  // to an existing proxy selector (never to direct), while still failing closed on dialer detours.
  final fallbackProxy = _pickSingboxFallbackProxy(retained, proxyTags);
  final route = config['route'];
  if (fallbackProxy != null && route is Map<String, dynamic> && removedTags.isNotEmpty) {
    if (route['final'] is String && removedTags.contains(route['final'])) {
      route['final'] = fallbackProxy;
    }
    final rules = route['rules'];
    if (rules is List) {
      for (final rule in rules.whereType<Map<String, dynamic>>()) {
        if (rule['outbound'] is String && removedTags.contains(rule['outbound'])) {
          rule['outbound'] = fallbackProxy;
        }
      }
    }
  }

  // Replacing a dialer detour or an unknown reference would change transport chains.
  if (removedTags.isNotEmpty && _referencesRemovedTag(config, removedTags)) {
    return (content: null, failure: SpeedTestCompatibilityFailure.dependentRoute);
  }
  return (content: jsonEncode(config), failure: null);
}

String? _pickSingboxFallbackProxy(List<dynamic> retained, Set<String> proxyTags) {
  final maps = retained.whereType<Map<String, dynamic>>().toList();
  for (final group in maps) {
    final tag = group['tag'];
    if (group['type'] == 'selector' && tag is String && proxyTags.contains(tag)) return tag;
  }
  for (final group in maps) {
    final tag = group['tag'];
    if (_strategyTypes.contains(group['type']) && tag is String && proxyTags.contains(tag)) return tag;
  }
  return proxyTags.firstOrNull;
}

/// Repairs Clash / Mihomo YAML subscriptions whose speed-test groups (`url-test`,
/// `fallback`, `load-balance`) have no usable members or fail core conversion.
({String? content, SpeedTestCompatibilityFailure? failure}) repairClashSubscription(
  String content, {
  Set<String> extraRemovedTags = const {},
}) {
  final stripped = _stripBom(content);
  final Object? parsed;
  try {
    parsed = loadYaml(stripped);
  } catch (_) {
    return (content: content, failure: null);
  }
  if (parsed is! YamlMap) return (content: content, failure: null);
  final config = _toPlainValue(parsed);
  if (config is! Map<String, dynamic>) return (content: content, failure: null);
  final rawProxies = config['proxies'];
  final rawGroups = config['proxy-groups'];
  if (rawProxies is! List && rawGroups is! List) return (content: content, failure: null);
  if (rawGroups is! List || rawGroups.isEmpty) return (content: content, failure: null);

  final proxies = rawProxies is List ? rawProxies.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[];
  final proxyNames = <String>{
    for (final proxy in proxies)
      if (proxy['name'] is String && (proxy['name'] as String).trim().isNotEmpty) proxy['name'] as String,
  };
  final groups = rawGroups.whereType<Map<String, dynamic>>().toList();
  final groupNames = <String>{
    for (final group in groups)
      if (group['name'] is String && (group['name'] as String).trim().isNotEmpty) group['name'] as String,
  };
  final knownTargets = <String>{...proxyNames, ...groupNames, ..._clashBuiltinTargets};

  final empty = <Map<String, dynamic>>{};
  final removedNames = <String>{};
  var modified = false;

  void recordRemoved(Iterable<Map<String, dynamic>> items) {
    removedNames.addAll(items.map((g) => g['name']).whereType<String>().where((n) => n.isNotEmpty));
  }

  for (final group in groups) {
    final name = group['name'];
    final type = group['type'] is String ? (group['type'] as String).toLowerCase() : '';
    if (name is String && extraRemovedTags.contains(name) && _clashGroupTypes.contains(type)) {
      empty.add(group);
      continue;
    }
    if (!_clashGroupTypes.contains(type)) continue;
    final members = group['proxies'];
    if (members is! List) {
      // Groups relying solely on Mihomo `use:` / `filter:` without explicit proxies become empty in core.
      if (_clashSpeedTestTypes.contains(type)) empty.add(group);
      continue;
    }
    final validMembers = members.whereType<String>().where(knownTargets.contains).toList();
    if (validMembers.length != members.length) {
      modified = true;
      group['proxies'] = validMembers;
    }
    final nonBuiltin = validMembers.where((m) => !_clashBuiltinTargets.contains(m)).toList();
    if (validMembers.isEmpty || (_clashSpeedTestTypes.contains(type) && nonBuiltin.isEmpty)) {
      empty.add(group);
    }
  }

  if (empty.isEmpty && !modified) return (content: content, failure: null);

  recordRemoved(empty);
  while (true) {
    final newlyEmpty = <Map<String, dynamic>>[];
    for (final group in groups) {
      if (empty.contains(group)) continue;
      final type = group['type'] is String ? (group['type'] as String).toLowerCase() : '';
      if (!_clashGroupTypes.contains(type)) continue;
      final members = group['proxies'];
      if (members is! List || !members.any(removedNames.contains)) continue;
      final remaining = members.whereType<String>().where((m) => !removedNames.contains(m)).toList();
      final nonBuiltin = remaining.where((m) => !_clashBuiltinTargets.contains(m)).toList();
      if (remaining.isEmpty || (_clashSpeedTestTypes.contains(type) && nonBuiltin.isEmpty)) {
        newlyEmpty.add(group);
      } else {
        group['proxies'] = remaining;
      }
    }
    if (newlyEmpty.isEmpty) break;
    empty.addAll(newlyEmpty);
    recordRemoved(newlyEmpty);
  }

  if (proxyNames.isEmpty) return (content: null, failure: SpeedTestCompatibilityFailure.noProxy);

  final retainedGroups = rawGroups.where((g) => !empty.contains(g)).toList();
  config['proxy-groups'] = retainedGroups;

  final fallbackTarget = _pickClashFallbackTarget(retainedGroups, proxyNames);
  final rules = config['rules'];
  if (rules is List && removedNames.isNotEmpty) {
    config['rules'] = [
      for (final rule in rules)
        if (rule is String) _rewriteClashRuleTarget(rule, removedNames, fallbackTarget) else rule,
    ];
  }

  return (content: _encodeYamlDocument(config), failure: null);
}

/// Last-resort Clash YAML fallback: strips broken `proxy-groups` and dependent rules while
/// retaining all real `proxies` so the core can synthesize working selector/auto groups.
String? stripClashGroupsFallback(String content) {
  final stripped = _stripBom(content);
  final decoded = _tryDecodeBase64Text(stripped) ?? stripped;
  final Object? parsed;
  try {
    parsed = loadYaml(_stripBom(decoded));
  } catch (_) {
    return null;
  }
  if (parsed is! YamlMap) return null;
  final config = _toPlainValue(parsed);
  if (config is! Map<String, dynamic>) return null;
  final rawProxies = config['proxies'];
  if (rawProxies is! List) return null;
  final proxies = rawProxies.whereType<Map<String, dynamic>>().toList();
  if (proxies.isEmpty) return null;
  final minimal = <String, dynamic>{
    for (final entry in config.entries)
      if (entry.key != 'proxy-groups' && entry.key != 'rules' && entry.key != 'proxy-providers') entry.key: entry.value,
  };
  return _encodeYamlDocument(minimal);
}

String _pickClashFallbackTarget(List<dynamic> retainedGroups, Set<String> proxyNames) {
  final maps = retainedGroups.whereType<Map<String, dynamic>>().toList();
  for (final group in maps) {
    final name = group['name'];
    final type = group['type'] is String ? (group['type'] as String).toLowerCase() : '';
    if (type == 'select' && name is String && name.isNotEmpty) return name;
  }
  for (final group in maps) {
    final name = group['name'];
    if (name is String && name.isNotEmpty) return name;
  }
  return proxyNames.first;
}

String _rewriteClashRuleTarget(String rule, Set<String> removedNames, String fallbackTarget) {
  final parts = rule.split(',');
  if (parts.length < 2) return rule;
  var targetIndex = parts.length - 1;
  while (targetIndex > 0 && _clashRuleTrailingFlags.contains(parts[targetIndex].trim().toLowerCase())) {
    targetIndex--;
  }
  if (targetIndex <= 0) return rule;
  final target = parts[targetIndex].trim();
  if (!removedNames.contains(target)) return rule;
  parts[targetIndex] = fallbackTarget;
  return parts.join(',');
}

Object? _toPlainValue(Object? value) => switch (value) {
  YamlMap() => <String, dynamic>{
    for (final entry in value.entries) entry.key.toString(): _toPlainValue(entry.value),
  },
  YamlList() => [for (final item in value) _toPlainValue(item)],
  _ => value,
};

final _plainYamlKey = RegExp(r'^[A-Za-z0-9_-]+$');

String _yamlKey(String key) => _plainYamlKey.hasMatch(key) ? key : jsonEncode(key);

String _yamlScalar(Object? value) => switch (value) {
  null => 'null',
  bool() => value ? 'true' : 'false',
  int() => value.toString(),
  double() => value.isFinite ? value.toString() : 'null',
  String() => jsonEncode(value),
  _ => jsonEncode(value.toString()),
};

String _encodeYamlDocument(Map<String, dynamic> doc) {
  final buffer = StringBuffer();
  _writeYamlMap(buffer, doc, 0);
  return buffer.toString();
}

void _writeYamlMap(StringBuffer buffer, Map<String, dynamic> map, int indent) {
  final pad = ' ' * indent;
  for (final entry in map.entries) {
    final key = _yamlKey(entry.key);
    final value = entry.value;
    if (value is Map<String, dynamic>) {
      if (value.isEmpty) {
        buffer.writeln('$pad$key: {}');
      } else {
        buffer.writeln('$pad$key:');
        _writeYamlMap(buffer, value, indent + 2);
      }
    } else if (value is List) {
      if (value.isEmpty) {
        buffer.writeln('$pad$key: []');
      } else {
        buffer.writeln('$pad$key:');
        _writeYamlList(buffer, value, indent + 2);
      }
    } else {
      buffer.writeln('$pad$key: ${_yamlScalar(value)}');
    }
  }
}

void _writeYamlList(StringBuffer buffer, List<dynamic> list, int indent) {
  final pad = ' ' * indent;
  for (final item in list) {
    if (item is Map<String, dynamic>) {
      if (item.isEmpty) {
        buffer.writeln('$pad- {}');
      } else {
        final entries = item.entries.toList();
        final first = entries.first;
        final firstKey = _yamlKey(first.key);
        final firstVal = first.value;
        if (firstVal is Map<String, dynamic> && firstVal.isNotEmpty) {
          buffer.writeln('$pad- $firstKey:');
          _writeYamlMap(buffer, firstVal, indent + 4);
        } else if (firstVal is List && firstVal.isNotEmpty) {
          buffer.writeln('$pad- $firstKey:');
          _writeYamlList(buffer, firstVal, indent + 4);
        } else if (firstVal is Map<String, dynamic>) {
          buffer.writeln('$pad- $firstKey: {}');
        } else if (firstVal is List) {
          buffer.writeln('$pad- $firstKey: []');
        } else {
          buffer.writeln('$pad- $firstKey: ${_yamlScalar(firstVal)}');
        }
        if (entries.length > 1) {
          _writeYamlMap(buffer, {for (final e in entries.skip(1)) e.key: e.value}, indent + 2);
        }
      }
    } else if (item is List) {
      if (item.isEmpty) {
        buffer.writeln('$pad- []');
      } else {
        buffer.writeln('$pad-');
        _writeYamlList(buffer, item, indent + 2);
      }
    } else {
      buffer.writeln('$pad- ${_yamlScalar(item)}');
    }
  }
}

bool _referencesRemovedTag(Object? value, Set<String> tags) => switch (value) {
  String() => tags.contains(value),
  List() => value.any((child) => _referencesRemovedTag(child, tags)),
  Map() => value.values.any((child) => _referencesRemovedTag(child, tags)),
  _ => false,
};
