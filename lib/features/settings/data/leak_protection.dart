import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hiddify/singbox/model/singbox_config_option.dart';

const leakProtectionKey = 'relaydeck-leak-protection';
const leakProtectionBypassLanKey = 'relaydeck-leak-protection-bypass-lan';
const _remoteEncryptedDns = 'https://1.1.1.1/dns-query';
const _directEncryptedDns = 'https://dns.alidns.com/dns-query';

const _lanCidrs = ['10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '169.254.0.0/16', 'fc00::/7', 'fe80::/10'];

bool _isEncryptedDns(String address) {
  final normalized = address.trim().toLowerCase();
  return normalized.startsWith('https://') ||
      normalized.startsWith('tls://') ||
      normalized.startsWith('quic://') ||
      normalized.startsWith('h3://');
}

bool leakProtectionAvailable(SingboxConfigOption options) => options.enableTun && !options.routerMode;

List<Rule> leakProtectionRules(Iterable<Rule> rules, {bool bypassLan = false}) {
  final offset = bypassLan ? 2 : 1;
  return [
    Rule(name: 'relaydeck:block-stun', enabled: true, outbound: Outbound.block, protocols: [Protocol.stun], listOrder: 0),
    if (bypassLan)
      Rule(
        name: 'relaydeck:bypass-lan',
        enabled: true,
        outbound: Outbound.direct,
        ipCidrs: _lanCidrs,
        listOrder: 1,
      ),
    for (final rule in rules)
      if (rule.outbound != Outbound.direct && rule.outbound != Outbound.direct_with_fragment)
        rule.deepCopy()..listOrder = rule.listOrder + offset,
  ];
}

SingboxConfigOption protectVpnOptions(SingboxConfigOption options, {bool bypassLan = false}) {
  final rules = RouteRule()..mergeFromProto3Json(options.routeRule);
  final directDns = _isEncryptedDns(options.directDnsAddress) ? options.directDnsAddress : _directEncryptedDns;
  return options.copyWith(
    strictRoute: true,
    executeConfigAsIs: false,
    remoteDnsAddress: _remoteEncryptedDns,
    // Proxy server name resolution happens before the tunnel has an exit; keep it
    // encrypted while remaining reachable on restricted networks.
    directDnsAddress: directDns,
    routeRule: RouteRule(rules: leakProtectionRules(rules.rules, bypassLan: bypassLan)).toProto3Json()!
        as Map<String, dynamic>,
  );
}
