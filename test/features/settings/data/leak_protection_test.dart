import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/route_rules/notifier/rules_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/data/leak_protection.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('STUN is blocked before preserved rules, with no direct routing or mutation', () {
    final direct = Rule(name: 'direct', outbound: Outbound.direct, enabled: true);
    final fragment = Rule(name: 'fragment', outbound: Outbound.direct_with_fragment, enabled: true);
    final keep = Rule(name: 'proxy', domains: ['example.test'], listOrder: 0, enabled: true);
    final rules = leakProtectionRules([keep, direct, fragment]);
    expect(rules.map((rule) => rule.name), ['relaydeck:block-stun', 'proxy']);
    expect(rules.first.protocols, [Protocol.stun]);
    expect(rules.first.outbound, Outbound.block);
    expect(rules.first.listOrder, lessThan(rules.last.listOrder));
    expect(rules.last.domains, ['example.test']);
    expect(keep.listOrder, 0);
  });

  test('bypassLan allows private LAN CIDRs after STUN block while dropping other direct rules', () {
    final direct = Rule(name: 'direct', outbound: Outbound.direct, enabled: true);
    final keep = Rule(name: 'proxy', domains: ['example.test'], listOrder: 0, enabled: true);
    final rules = leakProtectionRules([keep, direct], bypassLan: true);
    expect(rules.map((rule) => rule.name), ['relaydeck:block-stun', 'relaydeck:bypass-lan', 'proxy']);
    expect(rules[0].listOrder, 0);
    expect(rules[1].outbound, Outbound.direct);
    expect(rules[1].listOrder, 1);
    expect(rules[1].ipCidrs, contains('192.168.0.0/16'));
    expect(rules[2].listOrder, 2);
  });

  test('uses reachable encrypted direct DNS by default and preserves custom encrypted direct DNS', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [rulesNotifierProvider.overrideWith(_NoRules.new)]);
    addTearDown(container.dispose);
    await container.read(sharedPreferencesProvider.future);
    final base = container.read(ConfigOptions.singboxConfigOptions);

    final protectedPlain = protectVpnOptions(base.copyWith(directDnsAddress: 'udp://223.5.5.5'));
    expect(protectedPlain.remoteDnsAddress, 'https://1.1.1.1/dns-query');
    expect(protectedPlain.directDnsAddress, 'https://dns.alidns.com/dns-query');

    final protectedCustom = protectVpnOptions(base.copyWith(directDnsAddress: 'https://doh.pub/dns-query'));
    expect(protectedCustom.directDnsAddress, 'https://doh.pub/dns-query');
  });
}

class _NoRules extends RulesNotifier {
  @override
  List<Rule> build() => [];
}
