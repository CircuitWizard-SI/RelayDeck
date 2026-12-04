import 'package:flutter/material.dart';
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
    final check = ref.watch(networkCheckProvider);
    final result = check.isLoading ? null : check.valueOrNull;
    final detail = switch (availability) {
      NetworkProbeAvailability.disconnected => _copy(context, '连接后检测服务和出口 IP', 'Connect to check services and exit IP'),
      NetworkProbeAvailability.localProxyDisabled => _copy(
        context,
        '开启 VPN 内本机代理后可检测',
        'Enable the local proxy to run checks',
      ),
      NetworkProbeAvailability.ready when check.isLoading => _copy(context, '正在检测当前线路', 'Checking current route'),
      NetworkProbeAvailability.ready when result?.exit != null =>
        '${_ipType(context, result!.exit!.type)} · ${result.exit!.ip}',
      NetworkProbeAvailability.ready => _copy(
        context,
        '检测服务、出口 IP 和网络质量',
        'Check services, exit IP, and network quality',
      ),
    };
    return RelaySurface(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () {
          if (availability == NetworkProbeAvailability.ready && !ref.read(networkProbeStartedProvider)) {
            ref.read(networkProbeStartedProvider.notifier).state = true;
          }
          showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            showDragHandle: true,
            constraints: const BoxConstraints(maxWidth: 620),
            builder: (_) => const _ServiceStatusSheet(),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: RelaySectionTitle(
            icon: Icons.radar_rounded,
            title: _copy(context, '服务状态', 'Service status'),
            detail: detail,
            action: const Icon(Icons.chevron_right_rounded),
          ),
        ),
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
      if (mounted) _start();
    } finally {
      if (mounted) setState(() => _enabling = false);
    }
  }

  void _start() {
    if (ref.read(networkProbeStartedProvider)) {
      ref.invalidate(networkCheckProvider);
    } else {
      ref.read(networkProbeStartedProvider.notifier).state = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final availability = ref.watch(networkProbeAvailabilityProvider);
    final check = ref.watch(networkCheckProvider);
    final starting = _enabling || check.isLoading;
    final result = starting ? null : check.asData?.value;
    return SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: .87,
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
          children: [
            RelaySectionTitle(
              icon: Icons.radar_rounded,
              title: _copy(context, '服务状态', 'Service status'),
              detail: _copy(context, '通过当前线路进行检测', 'Probes follow the current route'),
              action: IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: _copy(context, '重新检测', 'Check again'),
                onPressed: !starting && availability == NetworkProbeAvailability.ready ? _start : null,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(_copy(context, 'IPPure 专项测试', 'IPPure tests')),
              onPressed: () => openIpPureChecks(context),
            ),
            const SizedBox(height: 12),
            if (starting) ...[
              if (MediaQuery.disableAnimationsOf(context))
                Text(_copy(context, '正在检测…', 'Checking…'))
              else
                LinearProgressIndicator(semanticsLabel: _copy(context, '正在检测', 'Checking')),
              const SizedBox(height: 12),
            ] else if (availability == NetworkProbeAvailability.localProxyDisabled) ...[
              Text(
                _copy(
                  context,
                  '检测通过本机代理发出请求。开启本机代理后，应用会重新连接当前线路。',
                  'Checks use the local proxy. Turning it on reconnects the current route.',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: _enableLocalProxy,
                child: Text(_copy(context, '开启本机代理并检测', 'Enable local proxy and check')),
              ),
            ] else if (availability == NetworkProbeAvailability.disconnected)
              Text(_copy(context, '请先连接 VPN。', 'Connect the VPN first.'))
            else if (result != null) ...[
              _ExitMetrics(result: result),
              const SizedBox(height: 16),
              Text(_copy(context, '服务可达性', 'Service reachability'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                _copy(
                  context,
                  '结果基于公开入口的 HTTP 响应。账号登录、地区片库和付费功能需要单独验证。',
                  'Results describe HTTP access to public pages. Sign-in, regional catalogs, and paid features require separate checks.',
                ),
              ),
              const SizedBox(height: 8),
              for (final target in serviceCheckTargets.keys)
                if (result.services[target] case final value?) _ServiceRow(name: target, check: value),
            ] else
              FilledButton.tonal(onPressed: _start, child: Text(_copy(context, '开始检测', 'Start checks'))),
          ],
        ),
      ),
    );
  }
}

class _ExitMetrics extends StatelessWidget {
  const _ExitMetrics({required this.result});
  final NetworkCheck result;

  @override
  Widget build(BuildContext context) {
    final exit = result.exit;
    final quality = result.quality;
    final median = quality.medianMs;
    final variation = quality.variationMs;
    final failed = quality.samples.length - quality.received;
    final qualityLabel = switch ((quality.received, median, variation)) {
      (0, _, _) => _copy(context, '未测通', 'No response'),
      (_, _, _) when failed > 0 || (variation ?? 0) > 150 => _copy(context, '有波动', 'Variable'),
      (_, final ms?, _) when ms <= 180 => _copy(context, '稳定', 'Stable'),
      _ => _copy(context, '响应偏慢', 'Slow response'),
    };
    return RelaySurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_copy(context, '出口 IP', 'Exit IP'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          if (exit == null)
            Text(_copy(context, '未能获取出口 IP', 'Exit IP unavailable'))
          else ...[
            SelectableText('${exit.ip} · ${_ipType(context, exit.type)}'),
            Text(
              [
                if (exit.asn case final asn?) 'AS$asn',
                if (exit.organization case final org?) org,
                if (exit.country case final country?) country,
                exit.source,
              ].join(' · '),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            '${_copy(context, '网络质量', 'Network quality')} · $qualityLabel',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Text('${_copy(context, '响应', 'Response')} ${median == null ? '—' : '$median ms'}'),
              Text('${_copy(context, '波动', 'Spread')} ${variation == null ? '—' : '$variation ms'}'),
              Text('${_copy(context, '失败', 'Failed')} $failed/${quality.samples.length}'),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _copy(context, '基于 5 次 Cloudflare HTTPS 探测', 'Based on 5 Cloudflare HTTPS probes'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String _ipType(BuildContext context, ExitIpType type) => switch (type) {
  ExitIpType.residential => _copy(context, '住宅宽带', 'Residential'),
  ExitIpType.hosting => _copy(context, '机房', 'Datacenter'),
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
        decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(10)),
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
          _ => Icon(_serviceIcons[name] ?? Icons.public_rounded, color: colors.onPrimaryContainer, size: 19),
        },
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.name, required this.check});
  final String name;
  final ServiceCheck check;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final (icon, label, color) = switch (check.status) {
      ServiceReachability.reachable => (Icons.check_circle_outline, _copy(context, '可达', 'Reachable'), s.primary),
      ServiceReachability.restricted => (Icons.lock_outline, _copy(context, '受限', 'Restricted'), s.tertiary),
      ServiceReachability.timeout => (Icons.timer_outlined, _copy(context, '超时', 'Timed out'), s.error),
      ServiceReachability.unavailable => (Icons.remove_circle_outline, _copy(context, '未测通', 'Unavailable'), s.error),
    };
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: _ServiceMark(name),
      title: Text(name),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            [
              label,
              if (check.status == ServiceReachability.reachable && check.ms != null) '${check.ms} ms',
              if (check.status != ServiceReachability.reachable && check.httpStatus != null) 'HTTP ${check.httpStatus}',
            ].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
