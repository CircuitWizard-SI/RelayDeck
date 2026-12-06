import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hiddify/singbox/model/singbox_config_option.dart';

const routingModeKey = 'relaydeck-routing-mode';

enum RoutingMode {
  rule,
  global,
  direct;

  static RoutingMode fromKey(Object? key) => switch (key) {
    'global' => global,
    'direct' => direct,
    _ => rule,
  };

  RoutingMode withProtection(bool protected) => protected && this == direct ? rule : this;

  SingboxConfigOption apply(SingboxConfigOption options) {
    if (this == rule) return options;

    final savedRules = RouteRule()..mergeFromProto3Json(options.routeRule);
    // Preserve explicit blocks, including the VPN's STUN rule. In global mode
    // the core's default outbound is already the current proxy selector.
    final rules = RouteRule(rules: savedRules.rules.where((rule) => rule.outbound == Outbound.block));
    if (this == direct) {
      final baseOrder = rules.rules.isEmpty
          ? 0
          : rules.rules.fold<int>(0, (last, rule) => rule.listOrder > last ? rule.listOrder : last) + 1;
      rules.rules.addAll([
        // A name-only rule is also compiled into a direct DNS rule by the core.
        Rule(
          name: 'relaydeck:direct-domain',
          enabled: true,
          outbound: Outbound.direct,
          domainRegexes: ['.+'],
          listOrder: baseOrder,
        ),
        Rule(
          name: 'relaydeck:direct-ip',
          enabled: true,
          outbound: Outbound.direct,
          ipCidrs: ['0.0.0.0/0', '::/0'],
          listOrder: baseOrder + 1,
        ),
      ]);
    }
    return options.copyWith(
      executeConfigAsIs: false,
      enableFakeDns: this != direct && options.enableFakeDns,
      routeRule: rules.toProto3Json()! as Map<String, dynamic>,
    );
  }
}
