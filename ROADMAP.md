# FitStreak — Дорожная карта к коммерческому релизу v1.0

## Текущий статус (на ветке `main`)
- [x] **Этап 1 (P0):** Единый биллинг (RevenueCat + RuStore), привязка Auth, композитные индексы и фильтрация лиг, укрепление Cloud Functions.
- [x] **Этап 2 (P0):** Контекстный Paywall, таймлайн 7-дневного триала + пуш на День 5, deep-links (пуши и виджет), Win-back пуши (День 3 и День 7), аналитика воронки.
- [x] **Аудит-спринт P0/P1** (коммит `c2e31cb`): фиксы плеера/аудиосессии, стриков/заморозок, оффлайн-очереди, `SubscriptionNotifier`, нативного виджета и RuStore токенов, Cloud Functions.
- [x] **Этап 3 (P1)** (коммит `c48915d`): сжатие ассетов/сплэшей/GIF (`_anim.webp`), Gradle-плагин `com.google.firebase.crashlytics:3.0.3`, проверенные релизные `googlePlay` AAB + split APK (`googlePlay` / `rustore`).
- [ ] **Этап 4 (P1) — СЛЕДУЮЩИЙ:** Архитектурная стабилизация, рефакторинг и Google UMP GDPR.
- [ ] **Этап 5 (P1):** Тесты бэкенда, E2E-воронки и Stress-QA матрица.
- [ ] **Этап 6 (P2):** CI/CD, юридические страницы, ASO и публикация в RuStore / Google Play.

> Последняя зелёная верификация на `main` (`c48915d`): `flutter analyze --no-pub` (0 замечаний), `flutter test --no-pub` (228/228), `integration_test/app_flow_test.dart` (1/1), `functions` (`npm run build && npm test`, 12/12).

## Жёсткие ограничения и правила проекта
- **НЕ изменять `firestore.rules`** до перехода на тариф Firebase **Blaze** после первых продаж.
- **Изоляция флаворов Android:** `ru.rustore.sdk:pay` и код из `android/app/src/rustore/` не должны попадать в сборку `googlePlay` (проверять DEX/ZIP: 0 упоминаний `ru/rustore/sdk` в `googlePlay`).
- **Окружение Windows (PowerShell 5.1):** использовать `;` вместо `&&`/`||`; для Flutter добавлять `C:\flutter\bin` в `$env:Path`; для Android/Gradle задавать `$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"`.
- **Ритм работы:** после каждого завершённого этапа прогонять полный набор тестов и `flutter analyze`, коммитить и пушить в `origin/main`; отвечать кратко на русском.

---

## Цель и утверждённые стратегические решения

Превратить `FitStreak` (`C:\Users\naval\src\flutter_application_1`, ветка `main`) в **самопродающийся, защищённый и стабильный коммерческий продукт**, готовый к публикации в сторах с высокой конверсией в платную подписку FitStreak Pro, низким весом дистрибутива и полной наблюдаемостью.

### Утверждённые решения основателя
1. **Целевые магазины v1.0:** **Google Play + RuStore (Android)**. Выход на **iOS App Store** выделен в **v1.1**.
2. **Тариф Firebase:** Запуск на бесплатном тарифе **Spark** (клиентская синхронизация, бесплатные композитные индексы Firestore, активная работа Google Play через RevenueCat и RuStore через RuStore Pay SDK, без модификации `firestore.rules` на этом этапе). После первых продаж — переход на **Blaze** с включением серверного античита (`ENABLE_CLOUD_FUNCTIONS=true`), вебхуков и строгих правил `firestore.rules` (через `firestore-rules-author`). Cloud Functions укрепляются и покрываются автотестами уже сейчас.
3. **Реклама:** Сохраняются только добровольные Rewarded-видео за кристаллы в Google Play + добавляется **Google UMP GDPR-согласие** (Этап 4).
4. **Локализация:** Сохраняется проверенная система `AppStrings` (RU/EN); неиспользуемая генерация ARB-файлов удаляется в Этапе 4.

### Уточнённые решения
1. **Момент первого Paywall (Этап 2):** Мягкий экран «План готов» в конце онбординга → сразу в бесплатный День 1 → первый автоматический Paywall после завершения 1-й тренировки (или по клику на Pro-курс / День 2 / баннер).
2. **Структура Paywall (Этап 2):** Фокус на 2 главных тарифа (**Год с 7 днями бесплатно** + **Месяц**) + компактный блок **«Навсегда» (Lifetime)** ниже + визуальный таймлайн триала (*Сегодня 0 ₽ → День 5 напомним → День 7 продление*).
3. **Уведомления и Win-back (Этап 2):** Максимум 2 мягких Win-back пуша (День 3 — дружелюбный от медведя «2 минуты на возвращение», День 7 — «Собери новую серию с короткой разминки») + локальное напоминание на День 5 триала (`id = 710`) + deep-linking по тапу на пуш и виджет рабочего стола; после Дня 7 — без спама.
4. **Сжатие медиа (Этап 3):** Пережатие splash-иконок и `Icon-512.png`, 4 тяжёлых GIF → `_anim.webp`, 4 музыкальных трека оффлайн + AAB (`googlePlay`) и `--split-per-abi` (`googlePlay` / `rustore`).
5. **Этап 4:** Полный Этап 4 до v1.0 (`WidgetsBindingObserver` в `MainShell`, Google UMP GDPR перед AdMob, `ErrorReporter.record`, `package_info_plus`, удаление ARB + безопасная декомпозиция `streak_provider.dart`, `path_screen.dart`, `profile_screen.dart`).
6. **Консоли сторов (Этап 6):** Подробный пошаговый чеклист настройки RuStore Console, Google Play Console и RevenueCat с точными SKU (`fitstreak_pro_yearly`, `fitstreak_pro_monthly`, `fitstreak_pro_lifetime`) и секретами CI.
7. **Юридические страницы (Этап 6):** GitHub Pages (`pavelkocherga220-eng.github.io/fitstreak/`) остаётся; реальный контактный email `pavelkocherga220@gmail.com` вместо `support@fitstreak.app` в `LegalConfig` и `docs/*.html`.
8. **Ритм поставки:** Коммит и пуш в `main` после каждого проверенного этапа; готовый APK для телефона — после Этапа 3 и финально после Этапа 5.

---

## Оставшиеся этапы (4–6)

### Этап 4 (P1) — Архитектурная стабилизация, рефакторинг и GDPR
- Перенос `WidgetsBindingObserver` (`flushCloud`, обновление дня, автосбор сундуков и перепланировка пушей) из `lib/screens/home_screen.dart` в корневой `lib/screens/main_shell.dart`.
- Замена `debugPrint` в `lib/services/` на `ErrorReporter.record(...)` (в catch-блоках ошибок).
- Интеграция **Google UMP SDK** (`ConsentInformation` / `ConsentForm` из `google_mobile_ads`) перед инициализацией AdMob + пункт настройки приватности при необходимости (`PrivacyOptionsRequirementStatus.required`).
- Безопасная декомпозиция крупных файлов (`lib/providers/streak_provider.dart`, `lib/screens/path_screen.dart`, `lib/screens/profile_screen.dart`), динамическая версия приложения через `package_info_plus`, удаление мёртвой ARB-генерации (`l10n.yaml`, `generate: true`, `app_*.arb` / `app_localizations*.dart` с обновлением `main.dart` и `test/workout_type_test.dart`).

### Этап 5 (P1) — Тесты бэкенда, E2E-воронки и Stress-QA
- Сквозные тесты воронки онбординга/пейволла/биллинга/deep-link, светлая и тёмная темы при `font_scale` `1.0 / 1.2 / 1.3`.
- Расширение тестов Cloud Functions и эмуляторная/устройственная Stress-QA матрица (холодный старт, прерывание аудиозвонком, оффлайн-очередь, смена/удаление аккаунта, Doze-пуши), финальный телефонный APK.

### Этап 6 (P2) — CI/CD, юридическая готовность, ASO и выкатка в сторы
- Полноценный `.github/workflows/ci.yml` (`functions` + `flutter analyze/test/integration` + подписанные релизные `aab` и `rustore split apk`).
- Обновление RU/EN юридических страниц в `docs/*.html` и `LegalConfig` (`pavelkocherga220@gmail.com`), Data Safety & Health Declaration.
- ASO-пакет и старт: быстрая выкатка в **RuStore** + параллельный **Google Play Closed Testing (12 тестеров / 14 дней)** → плавный Rollout `10% → 25% → 50% → 100%`. После первых продаж: апгрейд Firebase на **Blaze**, деплой `functions` и закрытие `firestore.rules` через `firestore-rules-author`.
- **v1.1 (после Android):** iOS App Store (`GoogleService-Info.plist`, Sign in with Apple, `DarwinInitializationSettings`, `REVENUECAT_IOS_KEY`).
