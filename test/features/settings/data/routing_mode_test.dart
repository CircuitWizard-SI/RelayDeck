import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/route_rules/notifier/rules_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_data_providers.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/data/routing_mode.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const override = {
    'enable-fake-dns': true,
    'route-rule': {
      'rules': [
        {
          'name': 'local',
          'enabled': true,
          'outbound': 'direct',
          'domains': ['local.example'],
        },
        {
          'name': 'blocked',
          'enabled': true,
          'outbound': 'block',
          'domains': ['blocked.example'],
        },
      ],
    },
  };

  late ProviderContainer container;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer(overrides: [rulesNotifierProvider.overrideWith(_NoRules.new)]);
    await container.read(sharedPreferencesProvider.future);
  });
  tearDown(() => container.dispose());

  test('rule mode is the upgrade default and restoring it brings back the profile rules', () async {
    final repo = container.read(configOptionRepositoryProvider);
    final select = container.read(ConfigOptions.routingMode.notifier).update;
    expect(container.read(ConfigOptions.routingMode), RoutingMode.rule);
    final original = repo.fullOptionsOverrided(jsonEncode(override)).getOrElse((error) => throw error);

    await select(RoutingMode.global);
    final global = repo.fullOptionsOverrided(jsonEncode(override)).getOrElse((error) => throw error);
    final globalRules = RouteRule()..mergeFromProto3Json(global.routeRule);
    expect(globalRules.rules.map((rule) => rule.name), ['blocked']);

    await select(RoutingMode.direct);
    final direct = repo.fullOptionsOverrided(jsonEncode(override)).getOrElse((error) => throw error);
    final directRules = RouteRule()..mergeFromProto3Json(direct.routeRule);
    expect(direct.enableFakeDns, isFalse);
    expect(directRules.rules.last.ipCidrs, ['0.0.0.0/0', '::/0']);
    // Direct fallback rules must strictly follow preserved block rules.
    expect(directRules.rules[0].name, 'blocked');
    expect(directRules.rules[1].listOrder, greaterThan(directRules.rules[0].listOrder));
    expect(directRules.rules[2].listOrder, greaterThan(directRules.rules[1].listOrder));
    expect(container.read(sharedPreferencesProvider).requireValue.getString(routingModeKey), 'direct');

    await select(RoutingMode.rule);
    expect(repo.fullOptionsOverrided(jsonEncode(override)).getOrElse((error) => throw error), original);
  });

  test('saved direct and profile overrides cannot bypass VPN protection', () async {
    await container.read(ConfigOptions.routingMode.notifier).update(RoutingMode.direct);
    await container.read(ConfigOptions.serviceMode.notifier).update(ServiceMode.tun);
    await container.read(ConfigOptions.leakProtection.notifier).update(true);
    final repo = container.read(configOptionRepositoryProvider);
    for (final mode in [RoutingMode.direct, RoutingMode.global]) {
      await container.read(ConfigOptions.routingMode.notifier).update(mode);
      final options = repo.fullOptionsOverrided(jsonEncode(override)).getOrElse((error) => throw error);
      expect(options.strictRoute, isTrue);
      final rules = RouteRule()..mergeFromProto3Json(options.routeRule);
      expect(rules.rules.first.outbound, Outbound.block);
      expect(rules.rules.first.protocols, [Protocol.stun]);
      expect(rules.rules.every((rule) => rule.outbound != Outbound.direct), isTrue);
    }
  });

  test('non-VPN service mode does not deadlock direct routing when leak protection preference is true', () async {
    await container.read(ConfigOptions.serviceMode.notifier).update(ServiceMode.systemProxy);
    await container.read(ConfigOptions.leakProtection.notifier).update(true);
    await container.read(ConfigOptions.routingMode.notifier).update(RoutingMode.direct);
    expect(container.read(ConfigOptions.effectiveLeakProtection), isFalse);
    final repo = container.read(configOptionRepositoryProvider);
    final options = repo.fullOptionsOverrided(jsonEncode(override)).getOrElse((error) => throw error);
    final rules = RouteRule()..mergeFromProto3Json(options.routeRule);
    expect(rules.rules.any((rule) => rule.name == 'relaydeck:direct-ip'), isTrue);
  });
}

class _NoRules extends RulesNotifier {
  @override
  List<Rule> build() => [];
}
