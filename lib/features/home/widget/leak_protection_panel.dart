import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class LeakProtectionPanel extends ConsumerWidget {
  const LeakProtectionPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final enabled = ref.watch(ConfigOptions.leakProtection);
    final bypassLan = ref.watch(ConfigOptions.leakProtectionBypassLan);
    final vpn = ref.watch(ConfigOptions.serviceMode) == ServiceMode.tun;
    final active = enabled && vpn;
    final title = zh ? '防泄露保护' : 'Leak protection';
    final subtitle = !vpn
        ? (zh ? '在快捷设置中切换到 VPN 模式后启用' : 'Switch to VPN in Quick settings')
        : active
        ? (zh
              ? '严格路由 · 加密 DNS · 拦截 STUN${bypassLan ? ' · 允许局域网' : ''}'
              : 'Strict routes · DoH · STUN block${bypassLan ? ' · LAN allowed' : ''}')
        : (zh ? '降低 WebRTC 和 DNS 暴露风险' : 'Reduce WebRTC and DNS exposure');
    return RelaySurface(
      padding: EdgeInsets.zero,
      active: active,
      accentColor: active ? relayEmerald : null,
      child: InkWell(
        onTap: () => showRelayModalSheet<void>(
          context: context,
          maxWidth: 520,
          builder: (context) => SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) {
                final enabled = ref.watch(ConfigOptions.leakProtection);
                final bypassLan = ref.watch(ConfigOptions.leakProtectionBypassLan);
                final vpn = ref.watch(ConfigOptions.serviceMode) == ServiceMode.tun;
                final active = enabled && vpn;
                final status = ref.watch(connectionNotifierProvider).valueOrNull;
                final editable = vpn && status is Disconnected;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RelaySectionTitle(
                      icon: Icons.shield_rounded,
                      title: title,
                      detail: !vpn
                          ? (zh ? '请先切换到 VPN 模式' : 'Switch to VPN mode first')
                          : (zh ? '断开 VPN 后可修改，下次连接生效' : 'Edit while disconnected. Applies on next connect.'),
                      accentColor: active ? relayEmerald : null,
                      active: active,
                      action: IconButton(
                        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        RelayStatusPill(
                          label: zh ? '严格路由' : 'Strict route',
                          color: active ? relayEmerald : Theme.of(context).colorScheme.onSurfaceVariant,
                          icon: Icons.alt_route_rounded,
                          compact: true,
                        ),
                        RelayStatusPill(
                          label: zh ? '加密 DNS' : 'Encrypted DNS',
                          color: active ? relayCyan : Theme.of(context).colorScheme.onSurfaceVariant,
                          icon: Icons.lock_rounded,
                          compact: true,
                        ),
                        RelayStatusPill(
                          label: zh ? 'STUN 拦截' : 'STUN block',
                          color: active ? relayViolet : Theme.of(context).colorScheme.onSurfaceVariant,
                          icon: Icons.videocam_off_rounded,
                          compact: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(zh ? '开启防泄露保护' : 'Enable leak protection'),
                      subtitle: Text(
                        zh
                            ? '暂停直连分流，使用加密 DNS 并拦截识别到的 STUN。'
                            : 'Pauses direct routing, uses encrypted DNS, and blocks detected STUN.',
                      ),
                      value: active,
                      onChanged: editable ? ref.read(ConfigOptions.leakProtection.notifier).update : null,
                    ),
                    if (vpn)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(zh ? '允许局域网直连（LAN）' : 'Allow local network (LAN)'),
                        subtitle: Text(
                          zh
                              ? '开启后仍可访问路由器、NAS 和本机局域网服务。'
                              : 'Keep access to routers, NAS, and local LAN devices while protected.',
                        ),
                        value: bypassLan,
                        onChanged: editable && enabled
                            ? ref.read(ConfigOptions.leakProtectionBypassLan.notifier).update
                            : null,
                      ),
                    const Divider(height: 20),
                    Text(
                      Platform.isAndroid
                          ? (zh
                                ? '断线时也要阻止外连，请在系统 VPN 设置开启「始终开启 VPN」和「阻止非 VPN 连接」。'
                                : 'For disconnect protection, enable Always-on VPN and Block connections without VPN in Android settings.')
                          : (zh
                                ? '防护在 VPN 工作期间生效。断开或隧道进程退出后，Windows 会恢复原有网络。'
                                : 'Protection applies while the tunnel is running. Windows resumes normal networking when it closes.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (Platform.isAndroid) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.settings_outlined),
                        label: Text(zh ? '打开系统 VPN 设置' : 'Open VPN settings'),
                        onPressed: () async {
                          try {
                            await const MethodChannel(
                              'com.hiddify.app/platform',
                            ).invokeMethod<bool>('open_vpn_settings');
                          } on PlatformException {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    zh ? '无法打开，请从系统设置中搜索 VPN' : 'Search for VPN in Android settings.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      zh
                          ? '用常用浏览器核对出口 IP、WebRTC 公网地址和 DNS。浏览器指纹和站点评分取决于设备和节点。'
                          : 'Check exit IP, public WebRTC addresses and DNS in your browser. Fingerprints and site ratings depend on your device and exit.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: RelaySectionTitle(
            icon: active ? Icons.verified_user_rounded : Icons.shield_outlined,
            title: title,
            detail: subtitle,
            accentColor: active ? relayEmerald : null,
            active: active,
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RelayStatusPill(
                  label: active ? (zh ? '已开启' : 'On') : (zh ? '未开启' : 'Off'),
                  color: active ? relayEmerald : Theme.of(context).colorScheme.onSurfaceVariant,
                  showDot: active,
                  compact: true,
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
