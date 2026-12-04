import 'dart:io';

import 'package:dartx/dartx.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:hiddify/core/app_info/app_info_provider.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/leak_protection_panel.dart';
import 'package:hiddify/features/home/widget/local_proxy_hint.dart';
import 'package:hiddify/features/home/widget/quick_pick_button.dart';
import 'package:hiddify/features/home/widget/region_panel.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/home/widget/routing_mode_panel.dart';
import 'package:hiddify/features/home/widget/service_status_panel.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/profile/widget/profile_tile.dart';
import 'package:hiddify/features/proxy/active/active_proxy_card.dart';
import 'package:hiddify/features/proxy/active/active_proxy_delay_indicator.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(translationsProvider).requireValue;
    final activeProfile = ref.watch(activeProfileProvider);
    final sheets = ref.read(bottomSheetsNotifierProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(9)),
              child: Image(image: AssetImage('assets/images/relaydeck_logo.webp'), width: 31, height: 31),
            ),
            Gap(10),
            Text(Constants.appName),
            Gap(8),
            AppVersionLabel(),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: t.pages.home.quickSettings,
            onPressed: sheets.showQuickSettings,
          ),
          const Gap(8),
        ],
      ),
      body: RelayStage(
        maxWidth: 980,
        child: CustomScrollView(
          physics: const ClampingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: LayoutBuilder(
                  builder: (context, limits) {
                    final connection = RelaySurface(
                      padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const ConnectionButton(relayStyle: true),
                          const Gap(4),
                          const Center(child: ActiveProxyDelayIndicator()),
                          if (activeProfile.valueOrNull != null) ...[const Gap(12), const QuickPickButton()],
                          const Gap(16),
                          const Divider(height: 1),
                          const Gap(14),
                          const RoutingModePanel(),
                        ],
                      ),
                    );
                    final controls = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (Platform.isAndroid || Platform.isWindows) ...[const LeakProtectionPanel(), const Gap(12)],
                        if (activeProfile.valueOrNull case final profile?) ...[
                          RegionPanel(key: ValueKey(profile.id), profileId: profile.id),
                          const Gap(12),
                          ProfileTile(profile: profile, isMain: true),
                        ],
                        const ActiveProxyFooter(),
                        const Gap(12),
                        const ServiceStatusPanel(),
                        const Gap(12),
                        FilledButton.tonalIcon(
                          key: const ValueKey('profile_add_button'),
                          icon: const Icon(Icons.link_rounded),
                          label: Text(t.pages.profiles.add),
                          onPressed: () => sheets.showAddProfile(manual: true),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.list_alt_rounded),
                          label: Text(t.pages.profiles.title),
                          onPressed: sheets.showProfilesOverview,
                        ),
                        const Center(child: LocalProxyHint()),
                      ],
                    );
                    return limits.maxWidth < 560
                        ? Column(
                            children: [
                              SizedBox(width: double.infinity, child: connection),
                              const Gap(16),
                              controls,
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: connection),
                              const Gap(24),
                              Expanded(child: controls),
                            ],
                          );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AppVersionLabel extends ConsumerWidget {
  const AppVersionLabel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);
    final version = ref.watch(appInfoProvider).requireValue.presentVersion;
    if (version.isBlank) return const SizedBox();
    return Semantics(
      label: t.common.version,
      child: Text(
        version,
        textDirection: TextDirection.ltr,
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}
