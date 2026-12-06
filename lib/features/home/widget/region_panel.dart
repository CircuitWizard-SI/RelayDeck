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
  'RU': '俄罗斯',
  'TR': '土耳其',
  'AR': '阿根廷',
  'BR': '巴西',
  'CH': '瑞士',
  'SE': '瑞典',
  'PL': '波兰',
  'PH': '菲律宾',
  'AE': '阿联酋',
  'MY': '马来西亚',
  'TH': '泰国',
  'VN': '越南',
  'ID': '印度尼西亚',
  'IN': '印度',
  'CN': '中国大陆',
  'IT': '意大利',
  'ES': '西班牙',
  'FI': '芬兰',
  'NO': '挪威',
  'IE': '爱尔兰',
  'NZ': '新西兰',
  'MX': '墨西哥',
  'CL': '智利',
  'ZA': '南非',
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
    final label = active ? state.regions.map((code) => _name(code, zh)).join(' / ') : (zh ? '地区偏好' : 'Region routing');
    final String detail;
    if (state.testing) {
      detail = zh ? '正在扫描本地区节点' : 'Scanning nodes in selected regions';
    } else if (state.failed) {
      detail = zh ? '部分策略未能切换，稍后复测' : 'Some groups could not switch. Retrying soon.';
    } else if (state.matched == 0) {
      detail = zh ? '尚未找到所选地区的可用节点' : 'No working node found in the selected regions yet';
    } else if (state.matched case final count?) {
      detail = zh
          ? '${state.switched > 0 ? '已自动切换 ${state.switched} 组 · ' : ''}已匹配 $count 组'
          : '${state.switched > 0 ? '${state.switched} switched · ' : ''}$count matched';
    } else {
      detail = active
          ? (zh ? '连接后自动巡检，异常时切线' : 'Monitors selected regions and fails over automatically')
          : (zh ? '支持单选或多选，优先保留可用地区节点' : 'Choose one or more regions to keep working nodes');
    }
    final noMotion = MediaQuery.disableAnimationsOf(context);
    return RelaySurface(
      padding: EdgeInsets.zero,
      active: state.testing || state.switched > 0,
      accentColor: state.testing ? relayCyan : (state.switched > 0 ? relayEmerald : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _showRegions(context, ref, zh),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (state.regions.length == 1)
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        color: theme.colorScheme.primaryContainer.withValues(alpha: .55),
                        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: .24)),
                      ),
                      child: Text(flagOf(state.regions.single), style: const TextStyle(fontSize: 22)),
                    )
                  else
                    RelayGlyph(Icons.public_rounded, active: active, accentColor: active ? relayCyan : null),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            if (state.fastest case final ms?) ...[
                              const SizedBox(width: 8),
                              RelayStatusPill(
                                label: '$ms ms',
                                color: ms <= 180 ? relayEmerald : relayAmber,
                                compact: true,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Semantics(
                          liveRegion: state.testing || state.switched > 0,
                          child: AnimatedSwitcher(
                            duration: noMotion ? Duration.zero : const Duration(milliseconds: 240),
                            layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
                            child: Text(
                              detail,
                              key: ValueKey(detail),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ),
                        if (state.node case final node?)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              node,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
          if (active) RelayScan(active: state.testing, accentColor: state.testing ? relayCyan : null),
        ],
      ),
    );
  }

  Future<void> _showRegions(BuildContext context, WidgetRef ref, bool zh) async {
    final current = ref.read(regionRoutingProvider).regions;
    final manual = ref.read(activeProfileProvider).valueOrNull?.keepTags.isNotEmpty ?? false;
    final profileProvider = profileRegionsProvider(profileId);
    ref.invalidate(profileProvider);
    final selected = await showRelayModalSheet<List<String>>(
      context: context,
      maxWidth: 520,
      maxHeightFactor: .76,
      contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      builder: (context) => _RegionPickerSheet(
        profileProvider: profileProvider,
        initial: current,
        manual: manual,
        zh: zh,
      ),
    );
    if (!context.mounted || selected == null) return;
    final routing = ref.read(regionRoutingProvider.notifier);
    final saved = selected.isEmpty ? await routing.clear(profileId) : await routing.chooseMany(profileId, selected);
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(zh ? '未能保存地区设置，请重试。' : 'Could not save the region. Try again.')));
    }
  }
}

class _RegionPickerSheet extends ConsumerStatefulWidget {
  const _RegionPickerSheet({
    required this.profileProvider,
    required this.initial,
    required this.manual,
    required this.zh,
  });

  final AutoDisposeFutureProvider<Map<String, int>> profileProvider;
  final List<String> initial;
  final bool manual;
  final bool zh;

  @override
  ConsumerState<_RegionPickerSheet> createState() => _RegionPickerSheetState();
}

class _RegionPickerSheetState extends ConsumerState<_RegionPickerSheet> {
  late final List<String> _picked = [...widget.initial];

  void _toggle(String code) {
    setState(() {
      if (_picked.contains(code)) {
        _picked.remove(code);
      } else {
        _picked.add(code);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final counts = ref.watch(widget.profileProvider).valueOrNull ?? {};
    final known = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final regions = <String>{..._picked, ...known, ..._common};
    final changed =
        _picked.length != widget.initial.length ||
        !_picked.every(widget.initial.contains);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RelaySectionTitle(
          icon: Icons.public_rounded,
          title: zh ? '选择偏好地区' : 'Choose preferred regions',
          detail: widget.manual
              ? (zh ? '保存后改为按地区自动选节点' : 'Saving replaces the manual node list')
              : (zh
                    ? '支持多选并与节点页同步 · 持续异常时自动切线'
                    : 'Multi-select, synced with Nodes. Switches if active node degrades.'),
          accentColor: relayCyan,
          action: IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ),
        const SizedBox(height: 10),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 8),
            itemCount: regions.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final code = regions.elementAt(index);
              final isSelected = _picked.contains(code);
              final count = counts[code];
              return Material(
                color: isSelected
                    ? s.primary.withValues(alpha: theme.brightness == Brightness.dark ? .22 : .12)
                    : s.surfaceContainerLow.withValues(alpha: .7),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _toggle(code),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? s.primary.withValues(alpha: .65) : s.outlineVariant.withValues(alpha: .55),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(flagOf(code), style: const TextStyle(fontSize: 22)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _name(code, zh),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (count != null) ...[
                          RelayStatusPill(
                            label: zh ? '$count 节点' : '$count',
                            color: isSelected ? s.primary : s.onSurfaceVariant,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Icon(
                          isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          color: isSelected ? s.primary : s.onSurfaceVariant,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (_picked.isNotEmpty || widget.initial.isNotEmpty) ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.clear_all_rounded, size: 18),
                label: Text(zh ? '不限地区' : 'All regions'),
                onPressed: () => Navigator.pop(context, const <String>[]),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  _picked.isEmpty
                      ? (zh ? '恢复不限地区' : 'Allow all regions')
                      : (zh ? '应用 (${_picked.length} 个地区)' : 'Apply (${_picked.length})'),
                ),
                onPressed: changed ? () => Navigator.pop(context, List<String>.unmodifiable(_picked)) : () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
