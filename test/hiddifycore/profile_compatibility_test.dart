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
    expect(removeEmptySpeedTestGroups(input), config([node, live, repaired]));
  });

  test('removes the parent when it has no remaining members', () {
    const parent = {
      'type': 'selector',
      'tag': 'Unusable parent',
      'outbounds': ['Empty auto'],
    };
    expect(removeEmptySpeedTestGroups(config([node, parent, broken])), config([node]));
  });

  test('does not treat a direct outbound as a usable proxy', () {
    expect(
      removeEmptySpeedTestGroups(
        config([
          broken,
          {'type': 'direct', 'tag': 'direct'},
        ]),
      ),
      isNull,
    );
  });

  test('fails closed when a real proxy still uses the empty group as a detour', () {
    expect(
      removeEmptySpeedTestGroups(
        config([
          {...node, 'detour': 'Empty auto'},
          broken,
        ]),
      ),
      isNull,
    );
  });

  test('does not rewrite valid subscriptions', () {
    final input = '\n${config([node, live])}\n';
    expect(removeEmptySpeedTestGroups(input), input);
  });
}
