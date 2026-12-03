import 'package:flutter/material.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/proxy/keep_top/country_names.dart';
import 'package:hiddify/features/proxy/keep_top/keep_tags_dialog.dart' show flagOf;
import 'package:hiddify/features/proxy/region/region_routing.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

const _common = ['HK', 'JP', 'SG', 'TW', 'US', 'KR', 'GB', 'DE'];
const _chineseNames = {
  'HK': '香港',
  'JP': '日本',
  'SG': '新加坡',
  'TW': '台湾',
  'US': '美国',
  'KR': '韩国',
  'GB': '英国',
  'DE': '德国',
  'CA': '加拿大',
  'AU': '澳大利亚',
  'NL': '荷兰',
  'FR': '法国',
  'MY': '马来西亚',
  'TH': '泰国',
  'VN': '越南',
  'ID': '印度尼西亚',
  'IN': '印度',
  'CN': '中国大陆',
};

String _name(String code, bool zh) => (zh ? _chineseNames[code] : null) ?? countryNames[code] ?? code;

class RegionPanel extends ConsumerWidget {
  const RegionPanel({super.key, required this.profileId});

  final String profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(regionRoutingProvider);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final label = state.region == null ? (zh ? '选择地区' : 'Choose region') : _name(state.region!, zh);
    final active = state.region != null;
    final String detail;
    if (state.testing) {
      detail = zh ? '?????????' : 'Scanning nodes in this region';
    } else if (state.failed) {
      detail = zh ? '????????????????????' : 'Some groups could not switch. Retrying soon.';
    } else if (state.matched == 0) {
      detail = zh ? '????????????????????' : 'No usable result. Current selections kept.';
    } else if (state.matched case final count?) {
      final delay = state.fastest == null ? '' : ' ? ${state.fastest} ms';
      detail = zh
          ? '${state.switched > 0 ? '????? ${state.switched} ? ? ' : ''}??? $count ?$delay'
          : '${state.switched > 0 ? '${state.switched} switched ? ' : ''}$count matched$delay';
    } else {
      detail = active
          ? (zh ? '??????????' : 'Automatically picks the fastest while connected')
          : (zh ? '????????????????????' : 'Automatically follow the fastest nodes in a region');
    }
    final noMotion = MediaQuery.disableAnimationsOf(context);
    return RelaySurface(
      padding: EdgeInsets.zero,
      active: state.testing || state.switched > 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: active
                ? Text(flagOf(state.region!), style: const TextStyle(fontSize: 23))
                : const RelayGlyph(Icons.radar_rounded),
            title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: state.testing || state.switched > 0,
                  child: AnimatedSwitcher(
                    duration: noMotion ? Duration.zero : const Duration(milliseconds: 240),
                    layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
                    child: Text(detail, key: ValueKey(detail)),
                  ),
                ),
                if (state.node case final node?)
                  Text(
                    node,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                  ),
              ],
            ),
            trailing: const Icon(Icons.keyboard_arrow_down_rounded),
            onTap: () => _showRegions(context, ref, zh),
          ),
          if (active) RelayScan(active: state.testing),
        ],
      ),
    );
  }

  Future<void> _showRegions(BuildContext context, WidgetRef ref, bool zh) async {
    final current = ref.read(regionRoutingProvider).region;
    final profileProvider = profileRegionsProvider(profileId);
    ref.invalidate(profileProvider);
    final selected = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (context) => Consumer(
        builder: (context, sheetRef, _) {
          final counts = sheetRef.watch(profileProvider).valueOrNull ?? {};
          final known = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
          final regions = <String>{...known, ..._common};
          return SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: RelaySurface(
              padding: const EdgeInsets.only(top: 10, bottom: 8),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .70),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 34,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    ListTile(
                      title: Text(
                        zh ? '选择地区' : 'Choose region',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        zh ? '各策略组独立测速并切换' : 'Retests while connected and picks the fastest node per group',
                      ),
                      trailing: IconButton(
                        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        children: [
                          for (final code in regions)
                            ListTile(
                              leading: Text(flagOf(code), style: const TextStyle(fontSize: 23)),
                              title: Text(_name(code, zh)),
                              trailing: current == code
                                  ? const Icon(Icons.check_circle_rounded)
                                  : switch (counts[code]) {
                                      final int count => Text(zh ? '$count 个节点' : '$count nodes'),
                                      null => null,
                                    },
                              onTap: () => Navigator.pop(context, code),
                            ),
                          if (current != null)
                            ListTile(
                              leading: const Icon(Icons.clear_rounded),
                              title: Text(zh ? '取消地区限制' : 'Clear region preference'),
                              subtitle: Text(zh ? '保留当前的策略选择' : 'Keep the current group selections'),
                              onTap: () => Navigator.pop(context, ''),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (!context.mounted || selected == null) return;
    final routing = ref.read(regionRoutingProvider.notifier);
    if (selected.isEmpty) {
      await routing.clear();
    } else {
      await routing.choose(selected);
    }
  }
}
