import 'package:flutter/material.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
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
    final state = ref.watch(quickPickProvider);
    final status = ref.watch(connectionNotifierProvider).valueOrNull;
    final mode = ref.watch(ConfigOptions.routingMode).withProtection(ref.watch(ConfigOptions.leakProtection));
    final disabled = state.running || status == null || status.isSwitching || mode == RoutingMode.direct;
    final count = '${state.index}/${state.count}';
    final label = switch (state.stage) {
      QuickPickStage.connecting => zh ? '正在连接…' : 'Connecting…',
      QuickPickStage.latency => zh ? '正在测候选节点延迟…' : 'Checking candidate latency…',
      QuickPickStage.download => zh ? '正在测下载 $count' : 'Testing download $count',
      QuickPickStage.upload => zh ? '正在测上传 $count' : 'Testing upload $count',
      QuickPickStage.applying => zh ? '正在应用优选节点…' : 'Applying best node…',
      _ => zh ? '一键优选' : 'Quick pick',
    };
    final result = state.result;
    final message = switch (state.stage) {
      QuickPickStage.noResult => zh ? '没有测齐三项的候选节点。' : 'No candidate completed all three tests.',
      QuickPickStage.failed => zh ? '测速或切换失败，请稍后再试。' : 'Could not finish testing or switching. Try again.',
      QuickPickStage.interrupted => zh ? '优选已中止。' : 'Quick pick interrupted.',
      _ when mode == RoutingMode.direct => zh ? '切到规则或全局后可优选。' : 'Switch to Rule or Global to use quick pick.',
      _ when !state.running && result == null => zh ? '综合延迟、下载和上传' : 'Balances latency, download, and upload',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('quick_pick_button'),
          style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(0, 46))),
          icon: state.running
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.bolt_rounded),
          onPressed: disabled ? null : ref.read(quickPickProvider.notifier).run,
          label: Text(label),
        ),
        if (message != null || result != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Semantics(
              liveRegion: true,
              child: Text(
                result == null
                    ? message!
                    : '${result.name}\n${result.delay} ms    ↓ ${formatMbps(result.download)}    '
                          '↑ ${formatMbps(result.upload)} Mbps',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
      ],
    );
  }
}
