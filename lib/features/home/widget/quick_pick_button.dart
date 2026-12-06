import 'package:flutter/material.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/proxy/quick_pick/quick_pick.dart';
import 'package:hiddify/features/proxy/widget/upload_speed.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/data/routing_mode.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class QuickPickButton extends ConsumerWidget {
  const QuickPickButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = ref.watch(quickPickProvider);
    final status = ref.watch(connectionNotifierProvider).valueOrNull;
    final mode = ref.watch(ConfigOptions.routingMode).withProtection(ref.watch(ConfigOptions.effectiveLeakProtection));
    final canStart = !state.running && status != null && !status.isSwitching && mode != RoutingMode.direct;
    final count = '${state.index}/${state.count}';
    final label = switch (state.stage) {
      QuickPickStage.connecting => zh ? '正在连接… · 点此取消' : 'Connecting… · Tap to cancel',
      QuickPickStage.latency => zh ? '测延迟中… · 点此取消' : 'Checking latency… · Tap to cancel',
      QuickPickStage.download => zh ? '测下载 $count · 点此取消' : 'Download $count · Tap to cancel',
      QuickPickStage.upload => zh ? '测上传 $count · 点此取消' : 'Upload $count · Tap to cancel',
      QuickPickStage.applying => zh ? '正在应用优选节点…' : 'Applying best node…',
      _ => zh ? '一键优选节点' : 'Smart quick pick',
    };
    final result = state.result;
    final message = switch (state.stage) {
      QuickPickStage.noResult => zh ? '没有测通的候选节点，请稍后重试。' : 'No candidate completed speed checks.',
      QuickPickStage.failed => zh ? '测速或切换失败，请稍后再试。' : 'Could not finish testing or switching. Try again.',
      QuickPickStage.interrupted => zh ? '优选已取消。' : 'Quick pick canceled.',
      _ when mode == RoutingMode.direct => zh ? '切到规则或全局后可优选。' : 'Switch to Rule or Global to use quick pick.',
      _ when !state.running && result == null => zh ? '综合评估延迟、下载与上传吞吐' : 'Balances latency, download, and upload',
      _ => null,
    };

    final canCancel = state.running && state.stage != QuickPickStage.applying;
    final onTap = state.running
        ? (canCancel ? ref.read(quickPickProvider.notifier).cancel : null)
        : (canStart ? ref.read(quickPickProvider.notifier).run : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: onTap == null
                ? null
                : state.running
                ? LinearGradient(
                    colors: [
                      relayAmber.withValues(alpha: .22),
                      relayRose.withValues(alpha: .22),
                    ],
                  )
                : const LinearGradient(
                    colors: [relayViolet, Color(0xff5b5ce6), Color(0xff0ea5e9)],
                  ),
            border: state.running
                ? Border.all(color: relayAmber.withValues(alpha: .55))
                : null,
            boxShadow: onTap != null && !state.running
                ? [
                    BoxShadow(
                      color: relayViolet.withValues(alpha: .32),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: FilledButton.icon(
            key: const ValueKey('quick_pick_button'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 46),
              backgroundColor: onTap == null ? null : Colors.transparent,
              foregroundColor: onTap == null
                  ? null
                  : state.running
                  ? (theme.brightness == Brightness.dark ? const Color(0xffffd180) : const Color(0xffb45309))
                  : Colors.white,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: state.running
                ? SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.brightness == Brightness.dark ? const Color(0xffffd180) : const Color(0xffb45309),
                    ),
                  )
                : const Icon(Icons.bolt_rounded, size: 20),
            onPressed: onTap,
            label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        if (result != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded, size: 14, color: relayMint),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          result.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: RelayMetricTile(
                          label: zh ? '延迟' : 'Ping',
                          value: '${result.delay} ms',
                          accentColor: result.delay <= 150 ? relayEmerald : relayAmber,
                          icon: Icons.speed_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: RelayMetricTile(
                          label: zh ? '下载' : 'Down',
                          value: '${formatMbps(result.download)} Mbps',
                          accentColor: relayCyan,
                          icon: Icons.south_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: RelayMetricTile(
                          label: zh ? '上传' : 'Up',
                          value: result.upload > 0 ? '${formatMbps(result.upload)} Mbps' : '—',
                          accentColor: colors.primary,
                          icon: Icons.north_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              liveRegion: true,
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ),
          ),
      ],
    );
  }
}
