/// Конфигурация целевого магазина приложений.
/// Задаётся при сборке через --dart-define=STORE_CHANNEL=google_play|rustore|appgallery|amazon|direct.
class StoreConfig {
  StoreConfig._();

  static const String channel = String.fromEnvironment(
    'STORE_CHANNEL',
    defaultValue: 'google_play',
  );

  static bool get isRuStore => channel.toLowerCase() == 'rustore';
  static bool get isGooglePlay => channel.toLowerCase() == 'google_play';

  static String get storeName {
    switch (channel.toLowerCase()) {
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
  static bool get adsSupported => isGooglePlay;
}