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
    final groups = (jsonDecode(repaired.content!)['outbounds'] as List).cast<Map<String, dynamic>>();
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
}
