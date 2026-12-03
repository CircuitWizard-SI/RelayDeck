import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hiddify/singbox/model/singbox_config_option.dart';

const leakProtectionKey = 'relaydeck-leak-protection';
const _encryptedDns = 'https://1.1.1.1/dns-query';

bool leakProtectionAvailable(SingboxConfigOption options) => options.enableTun && !options.routerMode;

List<Rule> leakProtectionRules(Iterable<Rule> rules) => [
  Rule(name: 'relaydeck:block-stun', enabled: true, outbound: Outbound.block, protocols: [Protocol.stun]),
  for (final rule in rules)
    if (rule.outbound != Outbound.direct && rule.outbound != Outbound.direct_with_fragment)
      rule.deepCopy()..listOrder = rule.listOrder + 1,
];

SingboxConfigOption protectVpnOptions(SingboxConfigOption options) {
  final rules = RouteRule()..mergeFromProto3Json(options.routeRule);
  return options.copyWith(
    strictRoute: true,
    executeConfigAsIs: false,
    remoteDnsAddress: _encryptedDns,
    // Proxy server name resolution can be needed before the tunnel has an exit.
    directDnsAddress: _encryptedDns,
    routeRule: RouteRule(rules: leakProtectionRules(rules.rules)).toProto3Json()! as Map<String, dynamic>,
  );
}
