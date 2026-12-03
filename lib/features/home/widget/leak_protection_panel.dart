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
    final vpn = ref.watch(ConfigOptions.serviceMode) == ServiceMode.tun;
    final title = zh ? '防泄露' : 'Leak protection';
    final subtitle = !vpn
        ? (zh ? '在快捷设置中切换到 VPN 模式' : 'Switch to VPN in Quick settings')
        : enabled
        ? (zh ? '已启用 · 严格路由、优先加密 DNS、拦截 STUN' : 'On · Strict routes, preferred DoH, STUN block')
        : (zh ? '降低 WebRTC 和 DNS 暴露风险' : 'Reduce WebRTC and DNS exposure');
    return RelaySurface(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(Icons.shield_outlined, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.keyboard_arrow_down_rounded),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          useRootNavigator: true,
          useSafeArea: true,
          isScrollControlled: true,
          constraints: const BoxConstraints(maxWidth: 520),
          backgroundColor: Colors.transparent,
          builder: (context) => Theme(
            data: relayTheme(Theme.of(context)),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.all(12),
              child: RelaySurface(
                child: SingleChildScrollView(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final enabled = ref.watch(ConfigOptions.leakProtection);
                      final status = ref.watch(connectionNotifierProvider).valueOrNull;
                      final editable = vpn && status is Disconnected;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(title),
                            subtitle: Text(
                              !vpn
                                  ? subtitle
                                  : zh
                                  ? '断开 VPN 后可修改，下次连接生效'
                                  : 'Edit while disconnected. Applies on next connect.',
                            ),
                            value: enabled && vpn,
                            onChanged: editable ? ref.read(ConfigOptions.leakProtection.notifier).update : null,
                          ),
                          Text(
                            zh
                                ? '暂停直连分流，优先通过 VPN 出口使用加密 DNS，并拦截识别到的 STUN。网页通话和局域网访问可能受影响。'
                                : 'Pauses direct routing, prefers encrypted DNS through the VPN, and blocks detected STUN. Browser calls and LAN access may be affected.',
                          ),
                          const SizedBox(height: 12),
                          Text(
                            Platform.isAndroid
                                ? (zh
                                      ? '断线时也要阻止外连，请在系统 VPN 设置开启「始终开启 VPN」和「阻止非 VPN 连接」。'
                                      : 'For disconnect protection, enable Always-on VPN and Block connections without VPN in Android settings.')
                                : (zh
                                      ? '防护在 VPN 工作期间生效。断开或隧道进程退出后，Windows 会恢复原有网络。'
                                      : 'Protection applies while the tunnel is running. Windows resumes normal networking when it closes.'),
                          ),
                          if (Platform.isAndroid)
                            TextButton.icon(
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
                          const SizedBox(height: 12),
                          Text(
                            zh
                                ? '用常用浏览器核对出口 IP、WebRTC 公网地址和 DNS。浏览器指纹和站点对出口的评分取决于设备和节点。'
                                : 'Check exit IP, public WebRTC addresses and DNS in your browser. Fingerprints and site ratings depend on your device and exit.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
