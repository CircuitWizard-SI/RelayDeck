import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/failures.dart';
import 'package:hiddify/features/profile/model/download_problem.dart';
import 'package:hiddify/features/settings/model/config_option_failure.dart';

import 'package:hiddify/hiddifycore/profile_compatibility.dart';

part 'profile_failure.freezed.dart';

@freezed
sealed class ProfileFailure with _$ProfileFailure, Failure {
  const ProfileFailure._();

  @With<UnexpectedFailure>()
  const factory ProfileFailure.unexpected([Object? error, StackTrace? stackTrace]) = ProfileUnexpectedFailure;

  const factory ProfileFailure.notFound() = ProfileNotFoundFailure;

  @With<ExpectedFailure>()
  const factory ProfileFailure.invalidUrl([String? message]) = ProfileInvalidUrlFailure;

  @With<ExpectedFailure>()
  const factory ProfileFailure.invalidConfig([String? message, ConfigOptionFailure? configOptionFailure]) =
      ProfileInvalidConfigFailure;

  /// The subscription could not be downloaded; [detail] is in technical words, for support.
  @With<ExpectedFailure>()
  const factory ProfileFailure.download(DownloadProblem problem, {int? statusCode, String? detail}) =
      ProfileDownloadFailure;

  @With<ExpectedFailure>()
  const factory ProfileFailure.cancelByUser([String? message]) = ProfileCancelByUserFailure;

  @override
  ({String type, String? message}) present(TranslationsEn t) {
    return switch (this) {
      ProfileUnexpectedFailure() => (type: t.errors.profiles.unexpected, message: null),
      ProfileNotFoundFailure() => (type: t.errors.profiles.notFound, message: null),
      ProfileInvalidUrlFailure(:final message) => (type: t.errors.profiles.invalidUrl, message: message),
      ProfileInvalidConfigFailure(:final message, :final configOptionFailure) =>
        configOptionFailure?.present(t) ?? (type: t.errors.profiles.invalidConfig, message: _configMessage(t, message)),
      ProfileCancelByUserFailure(:final message) => (type: t.errors.profiles.canceledByUser, message: message),
      ProfileDownloadFailure(:final problem, :final statusCode, :final detail) => _presentDownload(
        t,
        problem,
        statusCode,
        detail,
      ),
    };
  }

  static String? _configMessage(TranslationsEn t, String? message) {
    final zh = t.$meta.locale.languageCode == 'zh';
    final detail = switch (SpeedTestCompatibilityFailure.values
        .where((failure) => failure.code == message)
        .firstOrNull) {
      SpeedTestCompatibilityFailure.noProxy =>
        zh ? '删除空测速组后没有可用代理节点。' : 'No usable proxy remains after removing empty speed-test groups.',
      SpeedTestCompatibilityFailure.noProxyDefault =>
        zh ? '测速组已失效，其上级策略组也没有可代替它的代理成员。' : 'The empty speed-test group has no proxy replacement in its parent group.',
      SpeedTestCompatibilityFailure.dependentRoute =>
        zh
            ? '有路由规则或节点依赖空测速组，需要服务商更新配置。'
            : 'A route or a proxy depends on the empty speed-test group. The provider needs to update the configuration.',
      SpeedTestCompatibilityFailure.revalidation =>
        zh ? '清理空测速组后，配置仍未通过验证。' : 'The configuration still failed validation after removing empty speed-test groups.',
      null => null,
    };
    if (detail != null) {
      return zh ? '$detail 刷新失败时，原配置仍可使用。' : '$detail A failed refresh keeps the previous profile.';
    }
    if (message == null || !RegExp(r'outbound/urltest\[[^\r\n]*\]:\s*missing tags').hasMatch(message)) return message;
    return t.$meta.locale.languageCode == 'zh'
        ? '订阅的自动测速组没有可用成员。请让服务商检查该策略组，或换用服务商提供的 Clash / Mihomo 或通用订阅。刷新失败时，原配置仍可使用。'
        : 'A subscription speed-test group has no usable members. Ask the provider to check the group, or use their Clash / Mihomo or universal subscription. A failed refresh keeps the previous profile.';
  }

  /// The failure in plain words: the title, what happened, the things to try, then [detail].
  static PresentableError _presentDownload(TranslationsEn t, DownloadProblem problem, int? code, String? detail) {
    final text = problem.text(t, code: code);
    final tips = text.tips.map((tip) => '• $tip').join('\n');
    final errorCode = '${t.errors.download.errorCode}: ${problem.code(code)}';
    final details = detail == null || detail.isEmpty ? '' : '\n\n${t.errors.download.details}:\n$detail';
    return (type: text.title, message: '${text.why}\n\n$tips\n\n$errorCode$details');
  }
}
