import 'package:flutter/material.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/keep_top/country_names.dart';
import 'package:hiddify/features/proxy/keep_top/keep_tags_dialog.dart' show flagOf;
import 'package:hiddify/features/proxy/keep_top/keep_top.dart';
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
    final active = state.regions.isNotEmpty;
    final label = active ? state.regions.map((code) => _name(code, zh)).join(' / ') : (zh ? '选择地区' : 'Choose region');
    final String detail;
    if (state.testing) {
      detail = zh ? '正在扫描本地区节点' : 'Scanning nodes in this region';
    } else if (state.failed) {
      detail = zh ? '部分策略未能切换，稍后复测' : 'Some groups could not switch. Retrying soon.';
    } else if (state.matched == 0) {
      detail = zh ? '尚未找到所选地区的可用节点' : 'No working node found in the selected regions yet';
    } else if (state.matched case final count?) {
      final delay = state.fastest == null ? '' : ' · ${state.fastest} ms';
      detail = zh
          ? '${state.switched > 0 ? '已自动切换 ${state.switched} 组 · ' : ''}已匹配 $count 组$delay'
          : '${state.switched > 0 ? '${state.switched} switched · ' : ''}$count matched$delay';
    } else {
      detail = active
          ? (zh ? '连接后检测节点，异常时切换' : 'Checks nodes and switches when the active node degrades')
          : (zh ? '优先保留所选地区的可用节点' : 'Keep a working node in the selected region');
    }
    final noMotion = MediaQuery.disableAnimationsOf(context);
    return RelaySurface(
      padding: EdgeInsets.zero,
      active: state.testing || state.switched > 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: state.regions.length == 1
                ? Text(flagOf(state.regions.single), style: const TextStyle(fontSize: 23))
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
    final current = ref.read(regionRoutingProvider).regions;
    final manual = ref.read(activeProfileProvider).valueOrNull?.keepTags.isNotEmpty ?? false;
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
          final regions = <String>{...current, ...known, ..._common};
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
                        manual
                            ? (zh ? '选择地区后改为按地区自动选节点' : 'Choosing a region replaces the manual node list')
                            : (zh
                                  ? '与节点页同步 · 当前节点持续高延迟或不可用时才自动切换'
                                  : 'Synced with Nodes. Switches when the current node stays slow or unreachable.'),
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
                              trailing: current.contains(code)
                                  ? const Icon(Icons.check_circle_rounded)
                                  : switch (counts[code]) {
                                      final int count => Text(zh ? '$count 个节点' : '$count nodes'),
                                      null => null,
                                    },
                              onTap: () => Navigator.pop(context, code),
                            ),
                          if (current.isNotEmpty)
                            ListTile(
                              leading: const Icon(Icons.clear_rounded),
                              title: Text(zh ? '取消地区限制' : 'Clear region preference'),
                              subtitle: Text(zh ? '恢复从所有地区选节点' : 'Allow nodes from all regions'),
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
    final saved = selected.isEmpty ? await routing.clear(profileId) : await routing.choose(profileId, selected);
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(zh ? '未能保存地区设置，请重试。' : 'Could not save the region. Try again.')));
    }
  }
}
