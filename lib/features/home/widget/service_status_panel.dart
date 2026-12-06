import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/data/network_check_provider.dart';
import 'package:hiddify/features/home/data/network_probe.dart';
import 'package:hiddify/features/home/widget/ippure_checks_page.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:simple_icons/simple_icons.dart';

bool _zh(BuildContext context) => Localizations.localeOf(context).languageCode == 'zh';
String _copy(BuildContext context, String zh, String en) => _zh(context) ? zh : en;

class ServiceStatusPanel extends ConsumerWidget {
  const ServiceStatusPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = ref.watch(networkProbeAvailabilityProvider);
    final routeKey = ref.watch(networkRouteSignatureProvider);
    final check = ref.watch(networkCheckControllerProvider);
    final stale = check.isStaleFor(routeKey);
    final result = check.result;
    final reachableCount = result == null
        ? 0
        : result.services.values.where((item) => item.status == ServiceReachability.reachable).length;
    final totalCount = result?.services.length ?? 0;

    final detail = switch (availability) {
      NetworkProbeAvailability.disconnected => _copy(context, '连接后检测服务解锁与出口纯净度', 'Connect to check services and exit IP'),
      NetworkProbeAvailability.localProxyDisabled => _copy(
        context,
        '开启 VPN 内本机代理后可检测',
        'Enable the local proxy to run checks',
      ),
      NetworkProbeAvailability.ready when check.loading => _copy(context, '正在探测当前线路…', 'Checking current route…'),
      NetworkProbeAvailability.ready when stale => _copy(context, '线路已变更 · 点击重新检测', 'Route changed · Tap to recheck'),
      NetworkProbeAvailability.ready when result?.exit != null =>
        '${_ipType(context, result!.exit!.type)} · ${result.exit!.ip}',
      NetworkProbeAvailability.ready => _copy(
        context,
        '检测流媒体 / AI 解锁、出口 IP 与网络质量',
        'Check services, exit IP, and network quality',
      ),
    };

    final Color? accent = switch (availability) {
      NetworkProbeAvailability.ready when check.loading => relayCyan,
      NetworkProbeAvailability.ready when stale => relayAmber,
      NetworkProbeAvailability.ready when result != null => relayEmerald,
      _ => null,
    };

    return RelaySurface(
      padding: EdgeInsets.zero,
      active: check.loading,
      accentColor: check.loading ? relayCyan : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              showRelayModalSheet<void>(
                context: context,
                maxWidth: 660,
                maxHeightFactor: .88,
                contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                builder: (_) => const _ServiceStatusSheet(),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: RelaySectionTitle(
                icon: Icons.radar_rounded,
                title: _copy(context, '服务与出口检测', 'Service & exit check'),
                detail: detail,
                accentColor: accent,
                active: check.loading,
                action: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (availability == NetworkProbeAvailability.ready && !check.loading && result != null && !stale && totalCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: RelayStatusPill(
                          label: '$reachableCount/$totalCount',
                          color: reachableCount == totalCount ? relayEmerald : relayCyan,
                          compact: true,
                        ),
                      )
                    else if (availability == NetworkProbeAvailability.ready && stale)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: RelayStatusPill(
                          label: _copy(context, '待复测', 'Stale'),
                          color: relayAmber,
                          compact: true,
                        ),
                      ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          ),
          if (check.loading) const RelayScan(active: true, accentColor: relayCyan),
        ],
      ),
    );
  }
}

class _ServiceStatusSheet extends ConsumerStatefulWidget {
  const _ServiceStatusSheet();

  @override
  ConsumerState<_ServiceStatusSheet> createState() => _ServiceStatusSheetState();
}

class _ServiceStatusSheetState extends ConsumerState<_ServiceStatusSheet> {
  bool _enabling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final availability = ref.read(networkProbeAvailabilityProvider);
      if (availability != NetworkProbeAvailability.ready) return;
      final check = ref.read(networkCheckControllerProvider);
      final routeKey = ref.read(networkRouteSignatureProvider);
      if (!check.loading && (check.result == null || check.isStaleFor(routeKey))) {
        unawaited(ref.read(networkCheckControllerProvider.notifier).run());
      }
    });
  }

  Future<void> _enableLocalProxy() async {
    setState(() => _enabling = true);
    try {
      final connection = ref.read(connectionNotifierProvider.notifier);
      final profile = ref.read(activeProfileProvider).valueOrNull;
      if (!ref.read(ConfigOptions.enableMixedPort)) {
        await ref.read(ConfigOptions.enableMixedPort.notifier).update(true);
      }
      if (!ref.read(ConfigOptions.localProxyInVpn)) {
        await ref.read(ConfigOptions.localProxyInVpn.notifier).update(true);
      }
      await connection.reconnect(profile);
      if (mounted) unawaited(_start());
    } finally {
      if (mounted) setState(() => _enabling = false);
    }
  }

  Future<void> _start() => ref.read(networkCheckControllerProvider.notifier).run();

  @override
  Widget build(BuildContext context) {
    final availability = ref.watch(networkProbeAvailabilityProvider);
    final routeKey = ref.watch(networkRouteSignatureProvider);
    final check = ref.watch(networkCheckControllerProvider);
    final starting = _enabling || check.loading;
    final result = check.result;
    final stale = check.isStaleFor(routeKey);

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        RelaySectionTitle(
          icon: Icons.radar_rounded,
          title: _copy(context, '服务与出口检测', 'Service & exit check'),
          detail: _copy(context, '通过当前线路实时探测', 'Probes follow the current route'),
          accentColor: starting ? relayCyan : relayEmerald,
          active: starting,
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: _copy(context, '重新检测', 'Check again'),
                onPressed: !starting && availability == NetworkProbeAvailability.ready ? _start : null,
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: Text(_copy(context, '打开 IPPure 专项深度测试', 'Open IPPure deep tests')),
          onPressed: () => openIpPureChecks(context),
        ),
        const SizedBox(height: 12),
        if (starting) ...[
          const RelayScan(active: true, accentColor: relayCyan),
          const SizedBox(height: 8),
          Text(
            _copy(context, '正在并发检测出口 IP、网络波动与主流服务…', 'Checking exit IP, jitter, and services…'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
        ],
        if (availability == NetworkProbeAvailability.localProxyDisabled) ...[
          Text(
            _copy(
              context,
              '检测通过本机代理发出请求。开启本机代理后，应用会重新连接当前线路。',
              'Checks use the local proxy. Turning it on reconnects the current route.',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: _enabling ? null : _enableLocalProxy,
            child: Text(_copy(context, '开启本机代理并检测', 'Enable local proxy and check')),
          ),
        ] else if (availability == NetworkProbeAvailability.disconnected)
          Text(_copy(context, '请先连接 VPN 后再运行检测。', 'Connect the VPN first to run checks.'))
        else if (result != null) ...[
          if (stale && !starting) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: relayAmber.withValues(alpha: .14),
                border: Border.all(color: relayAmber.withValues(alpha: .4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: relayAmber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _copy(context, '线路或分流模式已变更，下方为上次结果。', 'Route or mode changed. Showing previous check.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton(onPressed: _start, child: Text(_copy(context, '立即复测', 'Recheck'))),
                ],
              ),
            ),
          ],
          _ExitMetrics(result: result),
          const SizedBox(height: 16),
          _ServiceGroups(services: result.services),
        ] else if (!starting)
          FilledButton.tonalIcon(
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: _start,
            label: Text(_copy(context, '开始检测', 'Start checks')),
          ),
      ],
    );
  }
}

class _ExitMetrics extends StatelessWidget {
  const _ExitMetrics({required this.result});
  final NetworkCheck result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final exit = result.exit;
    final quality = result.quality;
    final median = quality.medianMs;
    final variation = quality.variationMs;
    final failed = quality.samples.length - quality.received;
    final (qualityLabel, qualityColor) = switch ((quality.received, median, variation)) {
      (0, _, _) => (_copy(context, '未测通', 'No response'), relayRose),
      (_, _, _) when failed > 0 || (variation ?? 0) > 150 => (_copy(context, '有波动', 'Variable'), relayAmber),
      (_, final ms?, _) when ms <= 180 => (_copy(context, '极佳稳定', 'Stable'), relayEmerald),
      _ => (_copy(context, '响应偏慢', 'Slow'), relayAmber),
    };

    final riskScore = exit?.riskScore;
    final (riskLabel, riskColor) = switch (riskScore) {
      null => (null, s.primary),
      <= 25 => (_copy(context, '极纯净', 'Clean'), relayEmerald),
      <= 55 => (_copy(context, '中风险', 'Moderate'), relayAmber),
      _ => (_copy(context, '高风险', 'High risk'), relayRose),
    };

    return RelaySurface(
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.public_rounded, size: 16, color: s.primary),
              const SizedBox(width: 6),
              Text(_copy(context, '出口 IP 与纯净度', 'Exit IP & purity'), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const Spacer(),
              if (exit != null)
                RelayStatusPill(label: exit.source, color: s.primary, compact: true),
            ],
          ),
          const SizedBox(height: 8),
          if (exit == null)
            Text(_copy(context, '未能获取出口 IP', 'Exit IP unavailable'))
          else ...[
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    exit.ip,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [ui.FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _copy(context, '复制 IP', 'Copy IP'),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () {
                    unawaited(Clipboard.setData(ClipboardData(text: exit.ip)));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        duration: const Duration(seconds: 2),
                        content: Text(_copy(context, '已复制出口 IP：${exit.ip}', 'Copied exit IP: ${exit.ip}')),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                RelayStatusPill(
                  label: _ipType(context, exit.type),
                  color: exit.type == ExitIpType.residential || exit.type == ExitIpType.mobile ? relayEmerald : relayCyan,
                  icon: exit.type == ExitIpType.residential ? Icons.home_rounded : Icons.dns_rounded,
                  compact: true,
                ),
                if (exit.isBroadcast case final broadcast?)
                  RelayStatusPill(
                    label: broadcast ? _copy(context, '广播 IP', 'Broadcast') : _copy(context, '原生 IP', 'Native'),
                    color: broadcast ? relayAmber : relayEmerald,
                    compact: true,
                  ),
                if (exit.country case final country?)
                  RelayStatusPill(label: country, color: s.primary, compact: true),
              ],
            ),
            if (exit.asn != null || exit.organization != null) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (exit.asn case final asn?) 'AS$asn',
                  if (exit.organization case final org?) org,
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: s.onSurfaceVariant),
              ),
            ],
            if (riskScore != null && riskLabel != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    _copy(context, 'IPPure 风险评分', 'IPPure risk score'),
                    style: theme.textTheme.labelMedium?.copyWith(color: s.onSurfaceVariant),
                  ),
                  const Spacer(),
                  RelayStatusPill(label: '$riskScore / 100 · $riskLabel', color: riskColor, compact: true),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: (riskScore / 100).clamp(0.03, 1.0),
                  minHeight: 6,
                  color: riskColor,
                  backgroundColor: riskColor.withValues(alpha: .16),
                ),
              ),
            ],
          ],
          const Divider(height: 24),
          Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 16, color: qualityColor),
              const SizedBox(width: 6),
              Text(_copy(context, '链路质量', 'Link quality'), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const Spacer(),
              RelayStatusPill(label: qualityLabel, color: qualityColor, showDot: true, compact: true),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: RelayMetricTile(
                  label: _copy(context, '中位响应', 'Median'),
                  value: median == null ? '—' : '$median ms',
                  accentColor: median != null && median <= 180 ? relayEmerald : relayAmber,
                  icon: Icons.timer_outlined,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RelayMetricTile(
                  label: _copy(context, '抖动波动', 'Jitter'),
                  value: variation == null ? '—' : '$variation ms',
                  accentColor: variation != null && variation <= 120 ? relayCyan : relayAmber,
                  icon: Icons.graphic_eq_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RelayMetricTile(
                  label: _copy(context, '丢包失败', 'Loss'),
                  value: '$failed/${quality.samples.length}',
                  accentColor: failed == 0 ? relayEmerald : relayRose,
                  icon: Icons.signal_cellular_alt_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _copy(context, '基于 5 次 Cloudflare HTTPS 并发采样', 'Based on 5 Cloudflare HTTPS probes'),
            style: theme.textTheme.labelSmall?.copyWith(color: s.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ServiceGroups extends StatelessWidget {
  const _ServiceGroups({required this.services});
  final Map<String, ServiceCheck> services;

  static const _groups = <({String zh, String en, List<String> targets})>[
    (zh: 'AI 服务', en: 'AI Assistants', targets: ['ChatGPT', 'Claude', 'Gemini']),
    (
      zh: '流媒体与影音',
      en: 'Streaming & Media',
      targets: ['YouTube', 'Netflix', 'Disney+', 'Prime Video', 'Spotify', 'TikTok', 'Bilibili'],
    ),
    (zh: '常用与开发', en: 'Web & Dev', targets: ['Google', 'GitHub', 'Discord']),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth >= 460;
        final itemWidth = twoCols ? (constraints.maxWidth - 10) / 2 : constraints.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_copy(context, '服务可达性', 'Service reachability'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(
              _copy(
                context,
                '基于公开入口响应与重定向检测；账号登录、地区片库与付费功能需单独验证。',
                'Based on public endpoint responses and redirects; sign-in and regional catalogs require separate checks.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(color: s.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            for (final group in _groups) ...[
              if (group.targets.any(services.containsKey)) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 6),
                  child: Text(
                    _copy(context, group.zh, group.en),
                    style: theme.textTheme.labelLarge?.copyWith(color: s.primary, fontWeight: FontWeight.w800),
                  ),
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final target in group.targets)
                      if (services[target] case final value?)
                        SizedBox(width: itemWidth, child: _ServiceCard(name: target, check: value)),
                  ],
                ),
                const SizedBox(height: 6),
              ],
            ],
          ],
        );
      },
    );
  }
}

String _ipType(BuildContext context, ExitIpType type) => switch (type) {
  ExitIpType.residential => _copy(context, '住宅宽带', 'Residential'),
  ExitIpType.hosting => _copy(context, '机房 IP', 'Datacenter'),
  ExitIpType.mobile => _copy(context, '移动网络', 'Mobile'),
  ExitIpType.business => _copy(context, '企业网络', 'Business'),
  ExitIpType.education => _copy(context, '教育网络', 'Education'),
  ExitIpType.unknown => _copy(context, '类型未知', 'Unknown type'),
};

const _serviceIcons = {
  'Google': SimpleIcons.google,
  'GitHub': SimpleIcons.github,
  'YouTube': SimpleIcons.youtube,
  'ChatGPT': SimpleIcons.openai,
  'Netflix': SimpleIcons.netflix,
  'Prime Video': SimpleIcons.primevideo,
  'Spotify': SimpleIcons.spotify,
  'TikTok': SimpleIcons.tiktok,
  'Discord': SimpleIcons.discord,
  'Bilibili': SimpleIcons.bilibili,
};

class _ServiceMark extends StatelessWidget {
  const _ServiceMark(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final asset = switch (name) {
      'Claude' => 'claude',
      'Gemini' => 'gemini',
      _ => null,
    };
    return ExcludeSemantics(
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: colors.primaryContainer.withValues(alpha: .75), borderRadius: BorderRadius.circular(10)),
        child: switch ((name, asset)) {
          ('Disney+', _) => ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Image.asset('assets/images/services/disneyplus.png', width: 22, height: 22),
          ),
          (_, final vector?) => Image.asset(
            'assets/images/services/$vector.png',
            width: 19,
            height: 19,
            color: colors.onPrimaryContainer,
          ),
          _ => Icon(_serviceIcons[name] ?? Icons.public_rounded, color: colors.onPrimaryContainer, size: 18),
        },
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.name, required this.check});
  final String name;
  final ServiceCheck check;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final (icon, label, color) = switch (check.status) {
      ServiceReachability.reachable => (Icons.check_circle_rounded, _copy(context, '可达', 'OK'), relayEmerald),
      ServiceReachability.restricted => (Icons.lock_outline_rounded, _copy(context, '受限', 'Blocked'), relayAmber),
      ServiceReachability.timeout => (Icons.timer_off_outlined, _copy(context, '超时', 'Timeout'), relayRose),
      ServiceReachability.unavailable => (Icons.cancel_outlined, _copy(context, '不通', 'Down'), relayRose),
    };
    final detailText = [
      label,
      if (check.status == ServiceReachability.reachable && check.ms != null) '${check.ms} ms',
      if (check.status != ServiceReachability.reachable && check.httpStatus != null) '${check.httpStatus}',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: s.surfaceContainerLow.withValues(alpha: .72),
        border: Border.all(color: color.withValues(alpha: .28)),
      ),
      child: Row(
        children: [
          _ServiceMark(name),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 6),
          RelayStatusPill(label: detailText, color: color, icon: icon, compact: true),
        ],
      ),
    );
  }
}
