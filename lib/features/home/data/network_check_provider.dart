import 'dart:async';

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

final networkRouteSignatureProvider = Provider.autoDispose<String>((ref) {
  final profileId = ref.watch(activeProfileProvider.select((profile) => profile.valueOrNull?.id)) ?? '';
  final selectedTags =
      ref.watch(
        mainOutboundsNotifierProvider.select((groups) {
          final list = groups.valueOrNull;
          return list?.items.map((group) => group.items.map((item) => item.tag).join('\u0000')).join('\u0001');
        }),
      ) ??
      '';
  final routingMode = ref.watch(ConfigOptions.routingMode);
  final protected = ref.watch(ConfigOptions.effectiveLeakProtection);
  return '$profileId|${routingMode.name}|$protected|$selectedTags';
});

typedef NetworkCheckState = ({bool loading, NetworkCheck? result, String? checkedRoute, bool failed});

extension NetworkCheckStateX on NetworkCheckState {
  bool isStaleFor(String currentRoute) => result != null && checkedRoute != currentRoute;
}

final networkCheckControllerProvider = NotifierProvider<NetworkCheckController, NetworkCheckState>(
  NetworkCheckController.new,
);

class NetworkCheckController extends Notifier<NetworkCheckState> {
  NetworkProbe? _activeProbe;
  int _generation = 0;

  void _cancelActive() {
    _generation++;
    _activeProbe?.close();
    _activeProbe = null;
  }

  @override
  NetworkCheckState build() {
    ref.listen(networkProbeAvailabilityProvider, (_, next) {
      if (next != NetworkProbeAvailability.ready) {
        _cancelActive();
        state = (loading: false, result: null, checkedRoute: null, failed: false);
      }
    });
    // Cancel in-flight probes if the route changes, without silently re-running in the background.
    ref.listen(networkRouteSignatureProvider, (previous, next) {
      if (previous != null && previous != next && state.loading) {
        _cancelActive();
        state = (loading: false, result: state.result, checkedRoute: state.checkedRoute, failed: false);
      }
    });
    ref.onDispose(_cancelActive);
    return (loading: false, result: null, checkedRoute: null, failed: false);
  }

  Future<void> run() async {
    if (ref.read(networkProbeAvailabilityProvider) != NetworkProbeAvailability.ready) return;
    _cancelActive();
    final generation = _generation;
    final routeKey = ref.read(networkRouteSignatureProvider);
    final port = ref.read(ConfigOptions.mixedPort);
    final mode = ref.read(ConfigOptions.serviceMode);
    final auth = ref.read(ConfigOptions.localProxyAuth);
    final password = auth && mode != ServiceMode.systemProxy ? ref.read(ConfigOptions.lanSharingPassword) : '';
    final probe = NetworkProbe(port: port, password: password);
    _activeProbe = probe;
    state = (loading: true, result: state.result, checkedRoute: state.checkedRoute, failed: false);
    try {
      final result = await probe.run();
      if (generation != _generation) return;
      state = (loading: false, result: result, checkedRoute: routeKey, failed: false);
    } catch (_) {
      if (generation != _generation) return;
      state = (loading: false, result: state.result, checkedRoute: state.checkedRoute, failed: true);
    } finally {
      probe.close();
      if (identical(_activeProbe, probe)) _activeProbe = null;
    }
  }
}
