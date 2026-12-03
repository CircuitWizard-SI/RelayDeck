import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/settings/data/leak_protection.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';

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
}
