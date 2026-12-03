import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/data/network_probe.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

enum NetworkProbeAvailability { disconnected, localProxyDisabled, ready }

final networkProbeAvailabilityProvider = Provider.autoDispose<NetworkProbeAvailability>((ref) {
  if (!ref.watch(serviceRunningProvider)) return NetworkProbeAvailability.disconnected;
  final mode = ref.watch(ConfigOptions.serviceMode);
  final enabled = ref.watch(ConfigOptions.enableMixedPort);
  final localInVpn = ref.watch(ConfigOptions.localProxyInVpn);
  if (!enabled || (mode == ServiceMode.tun || mode == ServiceMode.router) && !localInVpn) {
    return NetworkProbeAvailability.localProxyDisabled;
  }
  return NetworkProbeAvailability.ready;
});

final networkProbeStartedProvider = StateProvider.autoDispose<bool>((ref) => false);

final networkCheckProvider = FutureProvider.autoDispose<NetworkCheck?>((ref) async {
  final started = ref.watch(networkProbeStartedProvider);
  final available = ref.watch(networkProbeAvailabilityProvider);
  if (!started || available != NetworkProbeAvailability.ready) return null;
  ref.watch(activeProfileProvider.select((profile) => profile.valueOrNull?.id));
  // Watch selected tags only. Delay and throughput updates do not invalidate a scan.
  ref.watch(
    mainOutboundsNotifierProvider.select((groups) {
      final list = groups.valueOrNull;
      return list?.items.map((group) => group.items.map((item) => item.tag).join('\u0000')).join('\u0001');
    }),
  );
  final port = ref.watch(ConfigOptions.mixedPort);
  final mode = ref.watch(ConfigOptions.serviceMode);
  final auth = ref.watch(ConfigOptions.localProxyAuth);
  final password = auth && mode != ServiceMode.systemProxy ? ref.watch(ConfigOptions.lanSharingPassword) : '';
  final probe = NetworkProbe(port: port, password: password);
  ref.onDispose(probe.close);
  try {
    return await probe.run();
  } finally {
    probe.close();
  }
});
