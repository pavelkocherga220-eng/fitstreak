/// Конфигурация целевого магазина приложений (Google Play или RuStore).
/// Задаётся при сборке через --dart-define=STORE_CHANNEL=google_play|rustore.
class StoreConfig {
  StoreConfig._();

  static const String channel = String.fromEnvironment(
    'STORE_CHANNEL',
    defaultValue: 'google_play',
  );

  static bool get isRuStore => channel.toLowerCase() == 'rustore';
  static bool get isGooglePlay => !isRuStore;

  static String get storeName => isRuStore ? 'RuStore' : 'Google Play';

  /// В RuStore-сборке Google AdMob отключён (не обслуживается в РФ).
  static bool get adsSupported => !isRuStore;
}