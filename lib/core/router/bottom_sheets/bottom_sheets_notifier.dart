import 'package:flutter/material.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/router/bottom_sheets/widgets/quick_settings_modal.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/core/router/go_router/go_router_notifier.dart';
import 'package:hiddify/features/app_based_routing/model/app_package_info.dart';
import 'package:hiddify/features/app_based_routing/overview/app_list_share_modal.dart';
import 'package:hiddify/features/connection/widget/connection_health_sheet.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/log/overview/logs_modals.dart';
import 'package:hiddify/features/profile/add/add_profile_modal.dart';
import 'package:hiddify/features/profile/overview/profiles_modal.dart';
import 'package:hiddify/utils/link_parsers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'bottom_sheets_notifier.g.dart';

@riverpod
class BottomSheetsNotifier extends _$BottomSheetsNotifier {
  @override
  void build() {}

  Future<T?> _show<T>({required Widget child, required bool isScrollControlled}) async {
    final context = rootNavKey.currentContext;
    if (context == null) return null;
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      constraints: BottomSheetConst.boxConstraints,
      isScrollControlled: isScrollControlled,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(10, 0, 10, MediaQuery.viewInsetsOf(context).bottom + 8),
        child: RelaySurface(padding: EdgeInsets.zero, child: child),
      ),
    );
  }

  /// The host the deep link would actually fetch from, for the confirmation
  /// message. [url] is the deep link itself (`hiddify://import/?url=...`), so
  /// its own host is always `import` — unwrap it to the subscription link first.
  String _deepLinkHost(String url) {
    final target = LinkParser.parse(url)?.url ?? url;
    final host = Uri.tryParse(target)?.host ?? '';
    return host.isNotEmpty ? host : target;
  }

  Future<void> showAddProfile({String? url, bool triggeredByDeepLink = false, bool manual = false}) async {
    if (url != null && triggeredByDeepLink) {
      // Preventing Zero-click SSRF
      final t = ref.watch(translationsProvider).requireValue;
      final isConfirmed = await ref
          .read(dialogNotifierProvider.notifier)
          .showConfirmation(
            title: t.dialogs.confirmation.addProfileByDeepLinkWarning.title,
            message: t.dialogs.confirmation.addProfileByDeepLinkWarning.message(host: _deepLinkHost(url)),
          );
      if (isConfirmed) {
        await _show(
          isScrollControlled: true,
          child: AddProfileModal(url: url, manual: manual),
        );
      }
    } else {
      await _show(
        isScrollControlled: true,
        child: AddProfileModal(url: url, manual: manual),
      );
    }
  }

  Future<void> showProfilesOverview() async => await _show(isScrollControlled: true, child: const ProfilesModal());

  Future<void> showQuickSettings() async => await _show(isScrollControlled: false, child: const QuickSettingsModal());

  Future<void> showLogsShare() async => await _show(isScrollControlled: false, child: const LogsShareModal());

  Future<void> showLogsRecent() async => await _show(isScrollControlled: false, child: const LogsRecentModal());

  Future<void> showConnectionHealth() async =>
      await _show(isScrollControlled: true, child: const ConnectionHealthSheet());

  Future<void> showAppListShare({
    required List<String> added,
    required List<String> removed,
    required Map<String, AppPackageInfo> apps,
  }) async => await _show(
    isScrollControlled: true,
    child: AppListShareModal(added: added, removed: removed, apps: apps),
  );
}
