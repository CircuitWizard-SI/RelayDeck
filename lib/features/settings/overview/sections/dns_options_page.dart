import 'package:flutter/material.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/widget/preference_tile.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class DnsOptionsPage extends HookConsumerWidget {
  const DnsOptionsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final fakeDns = ref.watch(ConfigOptions.enableFakeDns);
    final protected = ref.watch(ConfigOptions.effectiveLeakProtection);
    return Scaffold(
      appBar: AppBar(title: Text(t.pages.settings.dns.title)),
      body: RelayStage(
        maxWidth: 820,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            RelayPageBanner(
              icon: Icons.dns_rounded,
              title: t.pages.settings.dns.title,
              detail: protected
                  ? (zh ? '防泄露生效中：远端优先走加密 DNS，直连自动使用加密解析' : 'Leak protection active: encrypted remote & direct DNS enforced')
                  : (zh ? '分别控制代理隧道内与直连流量的域名解析策略' : 'Configure remote tunnel and direct DNS resolution'),
              accentColor: fakeDns ? relayCyan : null,
              active: fakeDns,
              trailing: RelayStatusPill(
                label: fakeDns ? 'FakeDNS ON' : 'FakeDNS OFF',
                color: fakeDns ? relayCyan : Theme.of(context).colorScheme.onSurfaceVariant,
                showDot: fakeDns,
                compact: true,
              ),
            ),
            const SizedBox(height: 16),
            RelaySettingsGroup(
              title: zh ? '远端解析（代理隧道）' : 'Remote DNS (proxy tunnel)',
              icon: Icons.vpn_lock_rounded,
              accentColor: relayCyan,
              children: [
                ValuePreferenceWidget(
                  value: ref.watch(ConfigOptions.remoteDnsAddress),
                  icon: Icons.vpn_lock_rounded,
                  preferences: ref.watch(ConfigOptions.remoteDnsAddress.notifier),
                  title: t.pages.settings.dns.remoteDns,
                ),
                ChoicePreferenceWidget(
                  selected: ref.watch(ConfigOptions.remoteDnsDomainStrategy),
                  preferences: ref.watch(ConfigOptions.remoteDnsDomainStrategy.notifier),
                  choices: DomainStrategy.values,
                  title: t.pages.settings.dns.remoteDnsDomainStrategy,
                  icon: Icons.sync_alt_rounded,
                  presentChoice: (value) => value.present(t),
                ),
                SwitchListTile.adaptive(
                  title: Text(t.pages.settings.dns.enableFakeDns),
                  secondary: const Icon(Icons.private_connectivity_rounded),
                  value: fakeDns,
                  onChanged: ref.read(ConfigOptions.enableFakeDns.notifier).update,
                ),
              ],
            ),
            const SizedBox(height: 16),
            RelaySettingsGroup(
              title: zh ? '直连解析（本地出口）' : 'Direct DNS (local exit)',
              icon: Icons.public_rounded,
              accentColor: relayEmerald,
              children: [
                ValuePreferenceWidget(
                  title: t.pages.settings.dns.directDns,
                  icon: Icons.public_rounded,
                  value: ref.watch(ConfigOptions.directDnsAddress),
                  preferences: ref.watch(ConfigOptions.directDnsAddress.notifier),
                ),
                ChoicePreferenceWidget(
                  selected: ref.watch(ConfigOptions.directDnsDomainStrategy),
                  preferences: ref.watch(ConfigOptions.directDnsDomainStrategy.notifier),
                  choices: DomainStrategy.values,
                  title: t.pages.settings.dns.directDnsDomainStrategy,
                  icon: Icons.sync_alt_rounded,
                  presentChoice: (value) => value.present(t),
                ),
              ],
            ),
            // SwitchListTile.adaptive(
            //   title: Text(t.pages.settings.dns.enableDnsRouting),
            //   secondary: const Icon(Icons.private_connectivity_rounded),
            //   value: ref.watch(ConfigOptions.enableDnsRouting),
            //   onChanged: ref.read(ConfigOptions.enableDnsRouting.notifier).update,
            // ),
          ],
        ),
      ),
    );
  }
}
