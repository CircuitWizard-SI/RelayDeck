import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/hiddifycore/profile_compatibility.dart';

void main() {
  const node = {'type': 'socks', 'tag': 'JP fixture', 'server': '192.0.2.1', 'server_port': 1080};
  const broken = {'type': 'urltest', 'tag': 'Empty auto', 'outbounds': null};
  const live = {
    'type': 'urltest',
    'tag': 'JP auto',
    'outbounds': ['JP fixture'],
  };
  String config(List<Object> outbounds) => jsonEncode({'outbounds': outbounds});

  test('retains real nodes and removes references to empty test groups from selectors', () {
    const selector = {
      'type': 'selector',
      'tag': 'Manual',
      'default': 'JP auto',
      'outbounds': ['Empty auto', 'JP auto'],
    };
    const repaired = {
      'type': 'selector',
      'tag': 'Manual',
      'default': 'JP auto',
      'outbounds': ['JP auto'],
    };
    final input = config([node, broken, live, selector]);
    expect(repairEmptySpeedTestGroups(input).content, config([node, live, repaired]));
  });

  test('removes the parent when it has no remaining members', () {
    const parent = {
      'type': 'selector',
      'tag': 'Unusable parent',
      'outbounds': ['Empty auto'],
    };
    expect(repairEmptySpeedTestGroups(config([node, parent, broken])).content, config([node]));
  });

  test('replaces the removed default with a proxy already in the selector', () {
    const direct = {'type': 'direct', 'tag': 'DIRECT'};
    const selector = {
      'type': 'selector',
      'tag': 'Manual',
      'default': 'Empty auto',
      'outbounds': ['Empty auto', 'DIRECT', 'JP fixture'],
    };
    final repaired = {
      ...selector,
      'default': 'JP fixture',
      'outbounds': ['DIRECT', 'JP fixture'],
    };
    expect(
      repairEmptySpeedTestGroups(config([node, direct, broken, selector])).content,
      config([node, direct, repaired]),
    );
  });

  test('resolves a nested proxy group before replacing an implicit default', () {
    const inner = {
      'type': 'selector',
      'tag': 'Nested',
      'outbounds': ['Empty auto', 'JP auto'],
    };
    const outer = {
      'type': 'selector',
      'tag': 'Outer',
      'outbounds': ['Empty auto', 'Nested'],
    };
    final repaired = repairEmptySpeedTestGroups(config([outer, inner, broken, live, node]));
    expect(repaired.failure, isNull);
    final groups = ((jsonDecode(repaired.content!) as Map<String, dynamic>)['outbounds'] as List).cast<Map<String, dynamic>>();
    expect(groups[0]['default'], 'Nested');
    expect(groups[1]['default'], 'JP auto');
  });

  test('does not replace a removed default with a direct connection', () {
    const direct = {'type': 'direct', 'tag': 'DIRECT'};
    const selector = {
      'type': 'selector',
      'tag': 'Manual',
      'default': 'Empty auto',
      'outbounds': ['Empty auto', 'DIRECT'],
    };
    expect(
      repairEmptySpeedTestGroups(config([node, direct, broken, selector])).failure,
      SpeedTestCompatibilityFailure.noProxyDefault,
    );
  });

  test('does not treat a direct outbound as a usable proxy', () {
    expect(
      repairEmptySpeedTestGroups(
        config([
          broken,
          {'type': 'direct', 'tag': 'direct'},
        ]),
      ).failure,
      SpeedTestCompatibilityFailure.noProxy,
    );
  });

  test('fails closed when a real proxy still uses the empty group as a detour', () {
    expect(
      repairEmptySpeedTestGroups(
        config([
          {...node, 'detour': 'Empty auto'},
          broken,
        ]),
      ).failure,
      SpeedTestCompatibilityFailure.dependentRoute,
    );
  });

  test('does not rewrite valid subscriptions', () {
    final input = '\n${config([node, live])}\n';
    expect(repairEmptySpeedTestGroups(input).content, input);
  });

  test('redirects sing-box route rules referencing a removed empty urltest group to a valid proxy selector', () {
    const selector = {
      'type': 'selector',
      'tag': 'Proxy',
      'outbounds': ['Empty auto', 'JP auto'],
    };
    final input = jsonEncode({
      'outbounds': [node, broken, live, selector],
      'route': {
        'rules': [
          {'geosite': 'openai', 'outbound': 'Empty auto'},
        ],
        'final': 'Empty auto',
      },
    });
    final repaired = repairEmptySpeedTestGroups('\uFEFF$input');
    expect(repaired.failure, isNull);
    final parsed = jsonDecode(repaired.content!) as Map<String, dynamic>;
    final route = parsed['route'] as Map<String, dynamic>;
    expect(route['final'], 'Proxy');
    expect(((route['rules'] as List).first as Map<String, dynamic>)['outbound'], 'Proxy');
  });

  test('repairs Clash YAML empty url-test groups and rewrites dependent rules safely', () {
    const clashYaml = '''
proxies:
  - name: "🇯🇵 Japan 01"
    type: vmess
    server: 192.0.2.1
    port: 443
proxy-groups:
  - name: "🚀 Proxy"
    type: select
    proxies:
      - "♻️ Empty Auto"
      - "🇯🇵 Japan 01"
  - name: "♻️ Empty Auto"
    type: url-test
    url: http://www.gstatic.com/generate_204
    interval: 300
    proxies: []
rules:
  - DOMAIN-SUFFIX,example.com,♻️ Empty Auto
  - IP-CIDR,192.0.2.0/24,♻️ Empty Auto,no-resolve
  - MATCH,🚀 Proxy
''';
    final repaired = repairRawSubscription(clashYaml);
    expect(repaired.failure, isNull);
    expect(repaired.content, isNotNull);
    expect(repaired.content, isNot(contains('Empty Auto')));
    expect(repaired.content, contains('Japan 01'));
    expect(repaired.content, contains('DOMAIN-SUFFIX,example.com,🚀 Proxy'));
    expect(repaired.content, contains('IP-CIDR,192.0.2.0/24,🚀 Proxy,no-resolve'));
  });

  test('extracts missing urltest group tag from core errors and removes it on retry', () {
    const error = 'FAILED outbound/urltest[🇺🇸 US Auto]: missing tags';
    expect(isMissingUrlTestTagsError(error), isTrue);
    final tag = extractMissingUrlTestTag(error);
    expect(tag, '🇺🇸 US Auto');

    const clashYaml = '''
proxies:
  - name: "HK 01"
    type: ss
    server: 192.0.2.1
    port: 443
  - name: "US unsupported"
    type: anytls
    server: 192.0.2.2
    port: 443
proxy-groups:
  - name: "Main"
    type: select
    proxies:
      - "🇺🇸 US Auto"
      - "HK 01"
  - name: "🇺🇸 US Auto"
    type: url-test
    proxies:
      - "US unsupported"
rules:
  - MATCH,Main
''';
    final repaired = repairRawSubscription(clashYaml, extraRemovedTags: {tag!});
    expect(repaired.failure, isNull);
    expect(repaired.content, isNot(contains('US Auto')));
    expect(repaired.content, contains('HK 01'));
  });

  test('stripClashGroupsFallback preserves usable proxies when all groups fail', () {
    const clashYaml = '''
proxies:
  - name: "SG 01"
    type: trojan
    server: 192.0.2.1
    port: 443
proxy-groups:
  - name: "Broken"
    type: url-test
    proxies: []
rules:
  - MATCH,Broken
''';
    final stripped = stripClashGroupsFallback(clashYaml);
    expect(stripped, isNotNull);
    expect(stripped, contains('SG 01'));
    expect(stripped, isNot(contains('proxy-groups:')));
    expect(stripped, isNot(contains('rules:')));
  });
}
