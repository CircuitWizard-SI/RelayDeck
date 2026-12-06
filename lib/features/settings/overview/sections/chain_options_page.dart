import 'package:flutter/material.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/chain/model/chain_enum.dart';
import 'package:hiddify/features/chain/notifier/chain_profile_notifier.dart';
import 'package:hiddify/features/chain/overview/chain_timeline.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/profile/overview/profiles_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/widget/preference_tile.dart';
import 'package:hiddify/features/settings/widget/warp_hop_options.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ChainOptionsPage extends HookConsumerWidget {
  const ChainOptionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final profiles = ref.watch(profilesNotifierProvider).value ?? [];
    final chainStatus = ref.watch(ConfigOptions.chainStatus);
    final active = chainStatus.isExtraSecurity() || chainStatus.isUnblocker();
    final statusColor = chainStatus.isExtraSecurity()
        ? relayEmerald
        : chainStatus.isUnblocker()
        ? relayCyan
        : theme.colorScheme.onSurfaceVariant;
    final statusLabel = chainStatus.isExtraSecurity()
        ? (zh ? '双重加密链' : 'Extra security')
        : chainStatus.isUnblocker()
        ? (zh ? '前置解锁链' : 'Unblocker')
        : (zh ? '单跳直连' : 'Off');

    return Scaffold(
      appBar: AppBar(title: Text(t.pages.settings.chain.title)),
      body: RelayStage(
        maxWidth: 820,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            RelayPageBanner(
              icon: Icons.webhook_rounded,
              title: t.pages.settings.chain.title,
              detail: t.pages.settings.chain.subtitle,
              accentColor: active ? statusColor : null,
              active: active,
              trailing: RelayStatusPill(label: statusLabel, color: statusColor, showDot: active, compact: true),
            ),
            const SizedBox(height: 16),
            RelaySurface(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              active: active,
              accentColor: active ? statusColor : null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ChainTimeline(level: ChainTimelineLevel.app),
                  ChainTimeline(
                    level: ChainTimelineLevel.extraSecurity,
                    childeren: chainStatus.isExtraSecurity()
                        ? switch (ref.watch(ConfigOptions.extraSecurityMode)) {
                            ChainMode.psiphon => [
                              ChoicePreferenceWidget(
                                selected: ref.watch(ConfigOptions.extraSecurityPsiphonRegion),
                                preferences: ref.watch(ConfigOptions.extraSecurityPsiphonRegion.notifier),
                                choices: PsiphonRegion.values,
                                title: t.pages.settings.chain.psiphon.selectServerRegion,
                                showFlag: true,
                                icon: Icons.place_rounded,
                                presentChoice: (value) => value.present(t),
                                onChanged: (val) async {
                                  await ref.read(ConfigOptions.extraSecurityPsiphonRegion.notifier).update(val);
                                },
                              ),
                              ValuePreferenceWidget(
                                value: ref.watch(ConfigOptions.extraSecurityPsiphonConduitPairingId),
                                preferences: ref.watch(ConfigOptions.extraSecurityPsiphonConduitPairingId.notifier),
                                title: t.pages.settings.chain.profile.conduitPairingId,
                                icon: Icons.link_rounded,
                                presentValue: (value) => value.isEmpty ? t.common.notSet : value,
                              ),
                            ],
                            ChainMode.warp => [WarpHopOptions(ConfigOptions.extraSecurityWarp)],
                            ChainMode.profile => [
                              ChoicePreferenceWidget(
                                selected: ref.watch(chainProfileNotifierProvider(ChainType.extraSecurity)).value,
                                preferences: ref.watch(ConfigOptions.extraSecurityProfileId.notifier),
                                choices: profiles,
                                title: t.pages.settings.chain.profile.selectProfile,
                                icon: Icons.view_list_rounded,
                                presentChoice: (value) => (value as ProfileEntity?)?.name ?? '',
                                autoUpdate: false,
                                onChanged: (val) async {
                                  if (val is ProfileEntity) {
                                    await ref.read(ConfigOptions.extraSecurityProfileId.notifier).update(val.id);
                                  }
                                },
                              ),
                            ],
                          }
                        : [],
                  ),
                  ChainTimeline(
                    level: ChainTimelineLevel.mainProfile,
                    childeren: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                        child: Text(
                          ref.watch(activeProfileProvider).value?.name ?? t.common.notSet,
                          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  ChainTimeline(
                    level: ChainTimelineLevel.unblocker,
                    childeren: chainStatus.isUnblocker()
                        ? switch (ref.watch(ConfigOptions.unblockerMode)) {
                            ChainMode.psiphon => [
                              ChoicePreferenceWidget(
                                selected: ref.watch(ConfigOptions.unblockerPsiphonRegion),
                                preferences: ref.watch(ConfigOptions.unblockerPsiphonRegion.notifier),
                                choices: PsiphonRegion.values,
                                title: t.pages.settings.chain.psiphon.selectServerRegion,
                                showFlag: true,
                                icon: Icons.place_rounded,
                                presentChoice: (value) => value.present(t),
                                onChanged: (val) async {
                                  await ref.read(ConfigOptions.unblockerPsiphonRegion.notifier).update(val);
                                },
                              ),
                              ValuePreferenceWidget(
                                value: ref.watch(ConfigOptions.unblockerPsiphonConduitPairingId),
                                preferences: ref.watch(ConfigOptions.unblockerPsiphonConduitPairingId.notifier),
                                title: t.pages.settings.chain.profile.conduitPairingId,
                                icon: Icons.link_rounded,
                                presentValue: (value) => value.isEmpty ? t.common.notSet : value,
                              ),
                            ],
                            ChainMode.warp => [WarpHopOptions(ConfigOptions.unblockerWarp)],
                            ChainMode.profile => [
                              ChoicePreferenceWidget(
                                selected: ref.watch(chainProfileNotifierProvider(ChainType.unblocker)).value,
                                preferences: ref.watch(ConfigOptions.unblockerProfileId.notifier),
                                choices: profiles,
                                title: t.pages.settings.chain.profile.selectProfile,
                                icon: Icons.view_list_rounded,
                                presentChoice: (value) => (value as ProfileEntity?)?.name ?? '',
                                autoUpdate: false,
                                onChanged: (val) async {
                                  if (val is ProfileEntity) {
                                    await ref.read(ConfigOptions.unblockerProfileId.notifier).update(val.id);
                                  }
                                },
                              ),
                            ],
                          }
                        : [],
                  ),
                  const ChainTimeline(level: ChainTimelineLevel.filtering),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// SwitchListTile.adaptive(
//   title: Text(t.pages.settings.warp.enable),
//   value: isWarpEnabled,
//   secondary: const Icon(Icons.cloud_rounded),
//   onChanged: (value) async {
//     await ref.read(ConfigOptions.enableWarp.notifier).update(value);
//     if (value) await ref.read(warpOptionNotifierProvider.notifier).genWarps();
//   },
// ),
// ListTile(
//   title: Text(t.pages.settings.warp.generateConfig),
//   subtitle: !isWarpEnabled
//       ? null
//       : warpOptions.when(
//           loading: () => null,
//           data: (_) => null,
//           error: (_, _) =>
//               Text(t.pages.settings.warp.missingConfig, style: TextStyle(color: theme.colorScheme.error)),
//         ),
//   trailing: warpOptions.isLoading
//       ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator())
//       : null,
//   leading: const Icon(Icons.build_rounded),
//   enabled: isWarpEnabled && !warpOptions.isLoading,
//   onTap: warpOptions.isLoading
//       ? null
//       : () async {
//           await ref.read(warpOptionNotifierProvider.notifier).genWarps();
//         },
// ),
// ChoicePreferenceWidget(
//   selected: ref.watch(ConfigOptions.warpDetourMode),
//   preferences: ref.watch(ConfigOptions.warpDetourMode.notifier),
//   enabled: isWarpEnabled,
//   choices: WarpDetourMode.values,
//   title: t.pages.settings.warp.detourMode,
//   icon: Icons.alt_route_rounded,
//   presentChoice: (value) => value.present(t),
// ),
