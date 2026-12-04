import 'package:flutter/material.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/data/routing_mode.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class RoutingModePanel extends ConsumerStatefulWidget {
  const RoutingModePanel({super.key});

  @override
  ConsumerState<RoutingModePanel> createState() => _RoutingModePanelState();
}

class _RoutingModePanelState extends ConsumerState<RoutingModePanel> {
  bool _applying = false;

  Future<void> _select(RoutingMode next, bool zh) async {
    if (_applying) return;
    final connection = ref.read(connectionNotifierProvider.notifier);
    setState(() => _applying = true);
    try {
      final saved = await connection.setRoutingMode(next);
      if (mounted && !saved) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(zh ? '未能保存分流模式，请重试。' : 'Could not save the routing mode. Try again.')));
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final protected = ref.watch(ConfigOptions.leakProtection);
    final mode = ref.watch(ConfigOptions.routingMode).withProtection(protected);
    final status = ref.watch(connectionNotifierProvider).valueOrNull;
    final switching = _applying || status?.isSwitching == true;
    final lockMessage = zh ? '防泄露开关已打开，直连不可用。' : 'Direct is unavailable while leak protection is enabled.';
    final description = switch (mode) {
      RoutingMode.rule => zh ? '按分流规则决定走代理或直连。' : 'Use routing rules to choose proxy or direct.',
      RoutingMode.global => zh ? '接管的流量统一走当前代理。' : 'Send captured traffic through the selected proxy.',
      RoutingMode.direct => zh ? '接管的流量直接联网，会使用本地出口。' : 'Use your local connection for captured traffic.',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(zh ? '分流模式' : 'Routing mode', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        SegmentedButton<RoutingMode>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4, vertical: 8)),
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected) ? colors.primary : null,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected) ? colors.onPrimary : null,
            ),
            textStyle: WidgetStatePropertyAll(theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
          ),
          segments: [
            ButtonSegment(value: RoutingMode.rule, label: Text(zh ? '规则' : 'Rule')),
            ButtonSegment(value: RoutingMode.global, label: Text(zh ? '全局' : 'Global')),
            ButtonSegment(
              value: RoutingMode.direct,
              label: Text(zh ? '直连' : 'Direct'),
              enabled: !protected,
              tooltip: protected ? lockMessage : null,
            ),
          ],
          selected: {mode},
          onSelectionChanged: switching ? null : (selection) => _select(selection.single, zh),
        ),
        const SizedBox(height: 6),
        Text(
          switching ? (zh ? '正在应用连接设置…' : 'Applying connection settings…') : description,
          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          semanticsLabel: switching ? (zh ? '正在应用连接设置' : 'Applying connection settings') : null,
        ),
        if (protected) ...[
          const SizedBox(height: 4),
          Text(lockMessage, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      ],
    );
  }
}
