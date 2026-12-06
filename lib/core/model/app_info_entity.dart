import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hiddify/core/model/environment.dart';

part 'app_info_entity.freezed.dart';

@freezed
class AppInfoEntity with _$AppInfoEntity {
  const AppInfoEntity._();

  const factory AppInfoEntity({
    required String name,
    required String version,
    required String buildNumber,
    required Release release,
    required String operatingSystem,
    required String operatingSystemVersion,
    required Environment environment,
  }) = _AppInfoEntity;

  /// Compatibility versions of the bundled `hiddify-core` (`sing-box` 1.13.0) reported to
  /// subscription panels so version-gated protocols (VLESS/Reality, Hysteria2, TUIC, AnyTLS)
  /// are never stripped because RelayDeck's own app version is 0.x.
  static const String compatibleCoreVersion = '5.9.15';
  static const String compatibleSingBoxVersion = '1.13.0';

  String get userAgent =>
      "HiddifyNext/$compatibleCoreVersion ($operatingSystem) RelayDeck/$version like ClashMeta v2ray sing-box $compatibleSingBoxVersion";

  String get presentVersion => environment == Environment.prod ? version : "$version ${environment.name}";

  /// formats app info for sharing
  String format() =>
      '''
$name v$version ($buildNumber) [${environment.name}]
${release.name} release
$operatingSystem [$operatingSystemVersion]''';
}
