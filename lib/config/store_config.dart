import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Конфигурация целевого магазина приложений и флагов окружения.
/// Задаётся при сборке через `--dart-define`:
/// - `STORE_CHANNEL=google_play|rustore|appgallery|amazon|direct`
/// - `BILLING_ENABLED=false|true` (по умолчанию `false` — Спящий биллинг)
/// - `ENABLE_CLOUD_FUNCTIONS=false|true` (по умолчанию `false` — Firebase Spark)
/// - `APPGALLERY_APP_ID=...` (ID приложения в Huawei AppGallery)
@immutable
class StoreConfig {
  final String channel;
  final bool billingEnabled;
  final bool enableCloudFunctions;
  final String appGalleryAppId;

  const StoreConfig({
    this.channel = 'google_play',
    this.billingEnabled = false,
    this.enableCloudFunctions = false,
    this.appGalleryAppId = '',
  });

  /// Читает значения из `--dart-define` (значения по умолчанию безопасны для Spark и Спящего биллинга).
  factory StoreConfig.fromEnvironment() => const StoreConfig(
        channel: String.fromEnvironment(
          'STORE_CHANNEL',
          defaultValue: 'google_play',
        ),
        billingEnabled: bool.fromEnvironment(
          'BILLING_ENABLED',
          defaultValue: false,
        ),
        enableCloudFunctions: bool.fromEnvironment(
          'ENABLE_CLOUD_FUNCTIONS',
          defaultValue: false,
        ),
        appGalleryAppId: String.fromEnvironment(
          'APPGALLERY_APP_ID',
          defaultValue: '',
        ),
      );

  String get _normalizedChannel => channel.trim().toLowerCase();

  bool get isRuStore => _normalizedChannel == 'rustore';
  bool get isAppGallery => _normalizedChannel == 'appgallery';
  bool get isGooglePlay => _normalizedChannel == 'google_play';

  String get storeName {
    switch (_normalizedChannel) {
      case 'rustore':
        return 'RuStore';
      case 'appgallery':
        return 'AppGallery';
      case 'amazon':
        return 'Amazon Appstore';
      case 'direct':
        return 'FitStreak';
      default:
        return 'Google Play';
    }
  }

  /// Google AdMob включён только в Google Play сборке.
  bool get adsSupported => isGooglePlay;

  /// Скины иконки (activity-alias) поддерживаются только в RuStore и Google Play.
  bool get iconSkinsSupported => isRuStore || isGooglePlay;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StoreConfig &&
        other.channel == channel &&
        other.billingEnabled == billingEnabled &&
        other.enableCloudFunctions == enableCloudFunctions &&
        other.appGalleryAppId == appGalleryAppId;
  }

  @override
  int get hashCode => Object.hash(
        channel,
        billingEnabled,
        enableCloudFunctions,
        appGalleryAppId,
      );

  @override
  String toString() =>
      'StoreConfig(channel: $channel, billingEnabled: $billingEnabled, '
      'enableCloudFunctions: $enableCloudFunctions, '
      'appGalleryAppId: $appGalleryAppId)';
}

/// Riverpod-провайдер конфигурации магазина для инъекции и подмены в тестах.
final storeConfigProvider = Provider<StoreConfig>(
  (ref) => StoreConfig.fromEnvironment(),
);
