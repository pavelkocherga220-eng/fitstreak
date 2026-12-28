# Исследование: авторизация, VK ID, App Check и шифрование Hive без Google Play Services

> **Статус:** Исследование по тикету [#16](https://github.com/pavelkocherga220-eng/fitstreak/issues/16) (родительская карта: #14)  
> **Контекст:** FitStreak (Flutter, Android `compileSdk/targetSdk = 36`, вкусы сборок `googlePlay` и `rustore`, каналы `google_play | rustore | appgallery | amazon | direct`, сейчас Firebase Spark mode, в перспективе Blaze + Cloud Functions).

---

## Краткое резюме

1. **Firebase Auth без GMS:** базовые методы (`signInAnonymously()`, `Email/Password`, `linkWithCredential()`, `reauthenticate()`, `delete()`) **не требуют Google Play Services** начиная с `firebase-auth` 20.0.0 (Firebase BoM 26.0.0+). Скрытые зависимости от GMS остаются только у `Google Sign-In`, Credential Manager, Phone Auth и silent-скоринга reCAPTCHA (при отсутствии GMS срабатывает WebView/браузерный fallback).
2. **VK ID → Firebase Auth:** нативного провайдера VK ID в Firebase нет, а стандартный Generic OIDC в Identity Platform **не подходит** (у VK ID нет `/.well-known/openid-configuration`, обязателен PKCE, нестандартный `device_id` и `POST /oauth2/user_info`, плюс бесплатный лимит Identity Platform OIDC — всего 50 MAU/проект). Рабочая схема — **Custom Tokens** (`admin.auth().createCustomToken`) на серверной стороне. В **Spark mode** безопасный серверный обмен невозможен (нет outbound-сети в Cloud Functions) — VK ID следует планировать на этап **Blaze**.
3. **Firebase App Check (`AndroidProvider.playIntegrity`):** работает на sideload/альтернативных сторах **только при наличии GMS** (и зарегистрированных SHA-256). На устройствах без GMS (Huawei без microG, AOSP/de-Googled) Play Integrity падает (`403` / unavailable). Пока Firestore и Functions находятся в режиме **Unenforced**, ошибки App Check **не блокируют** запросы. В текущем `lib/main.dart` есть баг: исключение в `FirebaseAppCheck.instance.activate()` пропускает `RemoteConfigService.init()`.
4. **Шифрование Hive (`HiveAesCipher` + `flutter_secure_storage`):** `EncryptedSharedPreferences` официально устарел и удалён в `flutter_secure_storage` v10+. Для FitStreak важно: (а) добавить `android:dataExtractionRules` в `AndroidManifest.xml` (одного `allowBackup="false"` недостаточно для Android 12+ D2D-переноса), (б) учитывать, что `resetOnError: true` при потере ключа Android Keystore в связке с Hive `crashRecovery: true` может **тихо обнулить** локальные данные, (в) шифровать только чувствительные ключи/отдельный бокс и не смешивать их с флагами онбординга.

### Сводная матрица (Spark сейчас vs Blaze позже)

| Компонент | Google Play (GMS) | RuStore / AppGallery / non-GMS | Spark (сейчас) | Blaze (позже) |
| :--- | :--- | :--- | :--- | :--- |
| **Anonymous Auth** | Работает без ограничений | Работает без GMS | Доступно (50k MAU бесплатно) | Доступно |
| **Email/Password + `linkWithCredential`** | Работает | Работает без GMS | Доступно (сохраняет `uid`) | Доступно |
| **Google Sign-In** | Работает | **Не работает** (нужен GMS) | Только для GMS-сборок | Только для GMS-сборок |
| **VK ID (`vkid_flutter_sdk`)** | Требует backend | Требует backend (сам SDK работает без GMS) | **Небезопасно/невозможно** в Cloud Functions | Рекомендуется через **Custom Token** |
| **App Check (`playIntegrity`)** | Работает (нужен SHA-256) | **Падает** без GMS | Держать **Unenforced** | Custom Provider (HMS / др.) или Unenforced для non-GMS |
| **Hive + Keystore** | Работает | Работает (AOSP Keystore) | Осторожно с `resetOnError` и миграцией | Аналогично + облачный бэкап |

---

## 1. Аудит текущего состояния FitStreak

Ключевые места в репозитории, влияющие на решения этого исследования:

- **[`lib/main.dart`](../../lib/main.dart#L95-L121):**
  - `StorageService.open()` вызывается на старте в `try/catch` с `debugPrint`.
  - Внутри одного общего `try/catch` последовательно выполняются `Firebase.initializeApp()`, настройка Crashlytics, **`FirebaseAppCheck.instance.activate(androidProvider: kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity)`** (строки 111–115) и **`await RemoteConfigService.init()`** (строка 116). Любое исключение из `activate()` **прерывает инициализацию Remote Config**.
- **[`lib/services/auth_service.dart`](../../lib/services/auth_service.dart#L20-L145):**
  - Поддерживается только `GoogleSignIn` (`signInWithGoogle()`), нет `signInAnonymously()`, `Email/Password`, `linkWithCredential()` и VK ID.
  - `deleteAccount()` (строки 57–108) выполняет re-auth только для `GoogleAuthProvider.PROVIDER_ID`; для остальных провайдеров стоит защитная проверка `lastSignInTime > 5 минут` с возвратом `DeleteAccountResult.requiresRecentLogin` до удаления данных в Firestore.
- **[`lib/services/storage_service.dart`](../../lib/services/storage_service.dart#L1-L14) и [`lib/services/streak_repository.dart`](../../lib/services/streak_repository.dart#L11-L85):**
  - Используется один незашифрованный бокс `fitstreak_box`. В нём смешаны прогресс (`fitstreak_data`, `fitstreak_data_backup`, `fitstreak_data_prev_owner`, `owner_uid`, `pro_freezes_granted_month`), флаги запуска (`disclaimer_accepted`, `onboarding_completed`), кэш подписки (`subscription_is_pro`) и оффлайн-очередь (`pending_sync_ops` в [`lib/services/backend_service.dart`](../../lib/services/backend_service.dart#L57)).
- **[`lib/providers/streak_cloud_sync.dart`](../../lib/providers/streak_cloud_sync.dart#L130-L291):**
  - При смене `user.uid` относительно `owner_uid` срабатывает `switchedAccount = true`: локальное состояние переносится в `prevOwnerKey` и сбрасывается перед загрузкой облака.
- **[`lib/services/subscription_service.dart`](../../lib/services/subscription_service.dart#L261-L320):**
  - `syncUser(firebaseUid)` связывает пользователя биллинга и читает `users/{uid}.is_pro`. Смена `uid` требует повторной синхронизации прав.
- **[`firestore.rules`](../../firestore.rules#L1-L82):**
  - Spark-режим (`ENABLE_CLOUD_FUNCTIONS` по умолчанию `false` в `BackendService`). Правила `isSignedIn()` и `isOwner(userId)` проверяют только `request.auth != null` и `request.auth.uid == userId`, а экономика ограничена диапазонами `validEconomyBounds()`.
- **[`android/app/src/main/AndroidManifest.xml`](../../android/app/src/main/AndroidManifest.xml#L1-L100):**
  - Настроен `android:allowBackup="false"` (строка 12), но **отсутствует `android:dataExtractionRules`** (актуально для Android 12+ при `targetSdk = 36`).
  - `MainActivity` использует `android:launchMode="singleTop"` (строка 42).
- **[`android/app/build.gradle.kts`](../../android/app/build.gradle.kts#L20-L60) и [`android/settings.gradle.kts`](../../android/settings.gradle.kts#L20-L26):**
  - `compileSdk = 36`, `targetSdk = 36`, `JavaVersion.VERSION_17`, Kotlin `2.4.0`, flavor-измерение `store` (`googlePlay`, `rustore`), `minSdk = flutter.minSdkVersion`.
- **[`lib/config/store_config.dart`](../../lib/config/store_config.dart#L1-L31):**
  - Уже есть готовый флаг канала `STORE_CHANNEL` (`google_play | rustore | appgallery | amazon | direct`).
- **[`pubspec.yaml`](../../pubspec.yaml#L45-L53):**
  - `firebase_core: ^3.1.1`, `firebase_auth: ^5.1.1`, `firebase_app_check: ^0.3.1`, `google_sign_in: ^6.2.1`, `cloud_firestore: ^5.0.2`, `cloud_functions: ^5.0.4`, `hive: ^2.2.3`, `hive_flutter: ^1.1.0`.

---

## 2. Firebase Auth на Android без Google Play Services

### Что работает без GMS
Согласно официальной документации Firebase о зависимостях от Google Play Services ([Dependencies on Google Play services](https://firebase.google.com/docs/android/android-play-services)) и анонсу команды Firebase ([Firebase Auth no longer depends on Play Services](https://firebase.blog/posts/2020/11/firebase-auth-no-longer-depends-on-play-services)):

- Начиная с **Firebase Authentication Android SDK 20.0.0** (Firebase BoM 26.0.0+), `firebase-auth` **полностью отвязан от Google Play Services** для базовых сценариев.
- Без GMS штатно работают:
  - `signInAnonymously()` ([Anonymous Authentication](https://firebase.google.com/docs/auth/android/anonymous-auth));
  - `createUserWithEmailAndPassword()` и `signInWithEmailAndPassword()` ([Password Authentication](https://firebase.google.com/docs/auth/android/password-auth));
  - `linkWithCredential(EmailAuthProvider.credential(...))` ([Link Multiple Auth Providers](https://firebase.google.com/docs/auth/android/account-linking));
  - `reauthenticateWithCredential()` и `user.delete()` ([Manage Users](https://firebase.google.com/docs/auth/android/manage-users)).
- Для **Cloud Firestore**, **Crashlytics** и **Remote Config** в базовых операциях GMS также не является жёстким блокером (в отличие от ряда функций Google Analytics, FCM и Google Sign-In) — сверяйте таблицу совместимости в [официальной документации](https://firebase.google.com/docs/android/android-play-services).

### Скрытые зависимости и подводные камни
1. **Конкретные провайдеры входа:** `google_sign_in` и Credential Manager зависят от Google Play Services. На Huawei/de-Googled устройствах кнопку «Войти через Google» следует скрывать (или проверять доступность GMS / `StoreConfig.isGooglePlay`).
2. **Phone Auth / reCAPTCHA Enterprise:** при включении Phone Auth или защиты **reCAPTCHA Enterprise** (в рамках Identity Platform) на устройствах без GMS Play Integrity недоступен, поэтому SDK откатывается на **WebView/браузерный reCAPTCHA-челлендж** ([Protect Firebase Auth with reCAPTCHA](https://firebase.google.com/docs/auth/android/phone-auth) / [reCAPTCHA Enterprise](https://firebase.google.com/docs/auth/configure-recaptcha)). Для работы fallback-редиректа домен `*.firebaseapp.com` должен оставаться в списке авторизованных доменов, а приложению нужен рабочий системный WebView/браузер.
3. **Email Enumeration Protection:** для всех проектов Firebase, созданных после 15 сентября 2023 года, защита от перечисления email включена по умолчанию ([Email Enumeration Protection](https://firebase.google.com/docs/auth/android/email-enumeration-protection)). Из-за этого:
   - метод `fetchSignInMethodsForEmail()` отключён и возвращает пустой список;
   - ошибки входа/регистрации обобщаются (`INVALID_LOGIN_CREDENTIALS`), поэтому UI FitStreak не должен обещать пользователю точное различение «почта не найдена» vs «неверный пароль».
4. **Сохранение `uid` при `linkWithCredential()`:** если пользователь начал анонимно (`signInAnonymously()`) и позже привязал Email/Password через `currentUser.linkWithCredential(...)`, его **`uid` не меняется**. Для FitStreak это идеально:
   - документы `users/{uid}` и `leaderboard/{uid}` остаются на месте;
   - `owner_uid` в `StreakRepository` не вызывает `switchedAccount = true`;
   - `PendingSyncOp.uid` в `BackendService` не отбрасываются при `flushQueue()`;
   - `SubscriptionNotifier.syncUser(uid)` сохраняет привязку подписки в биллинге.
   - Нужно обрабатывать конфликт `credential-already-in-use` / `email-already-in-use` (если у пользователя уже был аккаунт FitStreak с этим email — предложить обычный вход и предупредить о слиянии/переключении профиля).
5. **Re-authentication и удаление аккаунта:**
   - Операция `user.delete()` требует «свежего» входа (обычно **≤ 5 минут**), иначе Firebase вернёт `requires-recent-login` ([Manage Users](https://firebase.google.com/docs/auth/android/manage-users)).
   - Текущая защита в `AuthService.deleteAccount()` ([`lib/services/auth_service.dart:72-79`](../../lib/services/auth_service.dart#L72-L79)) корректно прерывает процесс до `_deleteCloudData(uid)`. При добавлении новых провайдеров нужно расширить логику:
     - **Email/Password:** запросить пароль и вызвать `user.reauthenticateWithCredential(EmailAuthProvider.credential(email, password))`.
     - **Anonymous:** если `lastSignInTime > 5 мин`, клиентский `reauthenticate` невозможен без потери `uid` — либо предупредить пользователя о повторном входе (привязка email), либо на этапе Blaze удалять аккаунт и данные через **Firebase Admin SDK** (на сервере ограничение `requires-recent-login` не действует).
     - **Custom Token (VK ID):** у клиентского Firebase Auth SDK **нет** метода `reauthenticateWithCustomToken`. Для свежего входа нужно заново получить новый custom token с бэкенда и вызвать `signInWithCustomToken()` (либо удалять через Admin SDK).
6. **Анонимные аккаунты в `firestore.rules`:** анонимный пользователь получает валидный `request.auth != null`, поэтому он сразу проходит `isSignedIn()` и `isOwner(userId)` в текущем `firestore.rules`. Если на этапе роста потребуется защитить лидерборд от анонимного спама, в правилах `/leaderboard/{userId}` достаточно добавить проверку `request.auth.token.firebase.sign_in_provider != 'anonymous'`.

---

## 3. Интеграция VK ID SDK с Firebase Auth на Android / Flutter

### Можно ли подключить VK ID напрямую как нативный или OIDC-провайдер?
**Нет.** По данным документации Firebase ([OpenID Connect](https://firebase.google.com/docs/auth/web/openid-connect)) и API VK ID ([VK ID OAuth 2.1](https://id.vk.ru/about/business/go/docs/ru/vkid/latest/vk-id/connection/api-integration/api-description)):

1. **Нативного провайдера VK ID** в Firebase Authentication нет.
2. **Прямой Generic OIDC-провайдер в Identity Platform несовместим с VK ID** по техническим причинам:
   - VK ID **не публикует** стандартный документ обнаружения `https://id.vk.ru/.well-known/openid-configuration` (обязательный для конфигурации Generic OIDC в Firebase);
   - обязателен **PKCE (`code_challenge_method=S256`)** и нестандартный параметр **`device_id`**, возвращаемый вместе с `code` и требуемый при обмене кода на токены (`POST https://id.vk.ru/oauth2/auth`);
   - эндпоинт `https://id.vk.ru/oauth2/user_info` принимает `POST` с `client_id` и `access_token` в теле запроса вместо стандартного `GET` с заголовком `Authorization: Bearer`.
3. **Лимит цен на OIDC в Identity Platform:** даже если поднять промежуточный OIDC-брокер (Keycloak / Authentik / прокси), бесплатный порог для SAML/OIDC в Identity Platform составляет всего **50 MAU на проект**, далее **$0.015 / MAU** ([Firebase Pricing](https://firebase.google.com/docs/pricing)), тогда как базовые провайдеры и Custom Tokens входят в **50 000 MAU бесплатно**.

### Единственно практичная архитектура: Custom Tokens (через Blaze / свой backend)
Схема работает по официальному руководству [Create Custom Tokens](https://firebase.google.com/docs/auth/admin/create-custom-tokens):

1. Клиент (Android / Flutter) проходит авторизацию через **`vkid_flutter_sdk`** / `vkid-android-sdk` (OAuth 2.1 + PKCE) и получает `code` + `device_id` (или `id_token` JWT).
2. Клиент отправляет `code`, `code_verifier`, `device_id` (или `id_token`) на ваш **доверенный сервер** (Cloud Functions 2nd gen на **Blaze** или внешний API).
3. Сервер обменивает код на токены на `https://id.vk.ru/oauth2/auth` (либо проверяет подпись `id_token` публичным ключом VK: поля `iss: "VK"`, `sub`, `app`, `exp`, `iat`, `jti: 21`), забирает профиль через `https://id.vk.ru/oauth2/user_info` и определяет стабильный `uid` (например, `vk:{user_id}`).
4. Сервер вызывает `admin.auth().createCustomToken(uid, claims)` (требуется роль **`roles/iam.serviceAccountTokenCreator`** / право `iam.serviceAccounts.signBlob`).
5. Клиент вызывает `FirebaseAuth.instance.signInWithCustomToken(token)`.

> [!IMPORTANT]
> **Влияние на Spark vs Blaze:** на тарифе **Spark** Cloud Functions не предоставляют полноценный outbound-доступ к внешним API (`id.vk.ru`), а полноценное использование Cloud Functions требует **Blaze** ([Firebase Pricing](https://firebase.google.com/docs/pricing)). Хранить `client_secret` VK ID или пытаться выпускать Firebase JWT на клиенте **категорически запрещено** — любой сервисный ключ позволяет выпускать токены для любого `uid` в проекте ([Create Custom Tokens](https://firebase.google.com/docs/auth/admin/create-custom-tokens)).

### Влияние на UX и миграцию аккаунтов в FitStreak
- **Риск смены UID:** при обычном вызове `signInWithCustomToken('vk:12345')` анонимный пользователь (`uid: anonABC`) **сменит UID**. В FitStreak это запустит `switchedAccount = true` в [`StreakCloudSync.loadFromCloud`](../../lib/providers/streak_cloud_sync.dart#L220-L234) и перенесёт старый прогресс в `prevOwnerKey`, очистив текущий экран до загрузки облака.
- **Решение на Blaze:** привязывать `vk_id` к **текущему** `uid` на бэкенде (передавая Firebase ID Token текущего анонимного пользователя при связывании), храня маппинг `vk_links/{vkUserId} -> firebaseUid` в Firestore (закрытом для клиентов в `firestore.rules`).

### Требования VK ID SDK для Flutter и Android
По данным официального пакета [`vkid_flutter_sdk`](https://pub.dev/packages/vkid_flutter_sdk) и [`VKCOM/vkid-android-sdk`](https://github.com/VKCOM/vkid-android-sdk):

- **Зависимость от GMS:** сам VK ID SDK **не зависит от Google Play Services** — подходит для RuStore и Huawei AppGallery.
- **Требования к окружению:** Flutter ≥ 3.10.6, Android SDK ≥ 21, Java 11+, Kotlin ≥ 2.0.20 (у FitStreak уже Java 17 и Kotlin `2.4.0` — полностью совместимо).
- **Android Gradle / `manifestPlaceholders`:**
  - подключение плагина `id("vkid.manifest.placeholders")` или ручное объявление `vkidClientId`, `vkidClientSecret`, `vkidRedirectHost = "vk.ru"`, `vkidRedirectScheme = "vk{CLIENT_ID}"`.
- **AndroidManifest:**
  - redirect URI формата `vk{CLIENT_ID}://vk.ru/blank.html`;
  - `<intent-filter>` с `ACTION_VIEW`, `CATEGORY_DEFAULT`, `CATEGORY_BROWSABLE`, `android:scheme="vk{CLIENT_ID}"`, `android:host="vk.ru"`, `android:pathPrefix="/blank.html"`;
  - проверка совместимости `android:launchMode`: в FitStreak сейчас `singleTop` ([`AndroidManifest.xml:42`](../../android/app/src/main/AndroidManifest.xml#L42)); для перехвата OAuth-редиректа рекомендуется протестировать поведение с `singleTask` (особенно в связке с `MainActivity` и виджетом рабочего стола) или вынести redirect-callback в отдельную Activity SDK.

---

## 4. Firebase App Check (`AndroidProvider.playIntegrity`) вне Google Play и без GMS

### Поведение Play Integrity на альтернативных сторах и non-GMS
По официальной документации Firebase App Check ([Play Integrity provider](https://firebase.google.com/docs/app-check/android/play-integrity-provider) и [Enable Enforcement](https://firebase.google.com/docs/app-check/enable-enforcement)):

- **Sideload / альтернативные сторы *с* GMS (например, Galaxy Store / RuStore на телефоне с GMS):** Play Integrity API **способен работать**, если:
  - в Google Cloud Console включён Play Integrity API;
  - в Firebase Console зарегистрированы **SHA-256 отпечатки всех используемых ключей подписи** (upload key, Google Play App Signing key, ключ для RuStore/APK-дистрибуции).
  - Примечание: при установке вне Google Play вердикт лицензирования/источника установки будет отличаться (не `PLAY_RECOGNIZED`), что может влиять на строгие политики, если они включены в Play Console.
- **Устройства *без* GMS (Huawei AppGallery / EMUI / HarmonyOS без microG, AOSP/de-Googled):**
  - Play Integrity API **не существует** на устройстве и гарантированно возвращает ошибку (`403 App attestation failed` или service unavailable).

### Unenforced vs Enforced в Spark и Blaze
- **Сам сервис App Check бесплатный** и доступен на обоих тарифах — Spark и Blaze ([Firebase Pricing](https://firebase.google.com/docs/pricing)).
- **Режим Unenforced (мониторинг):**
  - запросы к Cloud Firestore **проходят**, даже если App Check не смог выдать токен;
  - в консоли видны метрики доли верифицированных и неверифицированных запросов.
- **Режим Enforced:**
  - Cloud Firestore и Cloud Functions **жёстко отклоняют** любые запросы без валидного App Check токена.
  - **Вывод для FitStreak:** включение Enforced при одном только `AndroidProvider.playIntegrity` **сломает облачную синхронизацию у всех non-GMS пользователей (Huawei / de-Googled)**!

### Конкретные проблемы в FitStreak прямо сейчас
1. **Каскадный пропуск `RemoteConfigService.init()`:** в [`lib/main.dart:111-116`](../../lib/main.dart#L111-L116) вызов `FirebaseAppCheck.instance.activate(...)` и `RemoteConfigService.init()` лежат в одном `try/catch`. Если `activate()` выбросит исключение на non-GMS (или при сбое инициализации провайдера), Remote Config **вообще не инициализируется**, а ошибка потеряется в `debugPrint` вместо `ErrorReporter.record`.
2. **Устаревающий API `firebase_app_check`:** проект использует `firebase_app_check: ^0.3.1` (`androidProvider: AndroidProvider.playIntegrity`). При будущем обновлении на `firebase_app_check` `0.5.x+` параметр заменяется на объектный API (`providerAndroid: AndroidPlayIntegrityProvider()`).

### Поддерживаемые альтернативы
1. **Spark (сейчас):**
   - оставить Firestore в режиме **Unenforced** (мониторинг);
   - вынести `FirebaseAppCheck.instance.activate(...)` в **отдельный `try/catch`** с `ErrorReporter.record` (не ломая `RemoteConfigService.init()`);
   - активировать `AndroidProvider.playIntegrity` только для `StoreConfig.isGooglePlay` (или после проверки доступности GMS), собирая статистику покрытия в консоли.
2. **Blaze (позже):**
   - реализовать **Custom App Check Provider** ([Implement a custom App Check provider](https://firebase.google.com/docs/app-check/android/custom-provider)): клиент реализует `AppCheckProvider` / `AppCheckProviderFactory` (например, с HMS Safety Detect на Huawei или иной аттестацией), отправляет proof на ваш backend, а backend (Admin SDK `admin.appCheck().createToken()`) возвращает валидный App Check токен;
   - **не полагаться на App Check как единственную защиту экономики:** главная защита — **серверная валидация и лимиты в Cloud Functions + жёсткий `firestore.rules`** (блокировка клиентской записи в поля экономики после миграции на Blaze).

---

## 5. Локальное шифрование Hive (`HiveAesCipher` + `flutter_secure_storage`) на Android Keystore

### Как работает `HiveAesCipher` и его ограничения
По документации и исходному коду Hive ([Hive Encrypted Box](https://github.com/hivedb/hive)):
- `Hive.generateSecureKey()` генерирует криптографически стойкий 256-битный (32-байтный) ключ для **AES-256** (`HiveAesCipher`).
- **Важно:** Hive шифрует **только значения (values)** — имена ключей (`fitstreak_data`, `owner_uid`, `subscription_is_pro`, `pending_sync_ops`) остаются в файле бокса в открытом виде.
- **Опасность `crashRecovery`:** по умолчанию в Hive включён `crashRecovery: true`. Если открыть зашифрованный бокс с **неправильным или пересозданным ключом**, Hive может воспринять расшифрованные байты как повреждённый фрейм и **обрезать/очистить бокс**.

### Устаревание `EncryptedSharedPreferences` и `flutter_secure_storage` v10+
По документации пакета [`flutter_secure_storage`](https://pub.dev/packages/flutter_secure_storage):
- Google официально депрекейтнул библиотеку `androidx.security:security-crypto` (`EncryptedSharedPreferences`) из-за проблем производительности, невосстановимых сбоев Keystore на ряде OEM-прошивок и ограничений мультипроцессности.
- Начиная с **`flutter_secure_storage` v10+**, параметр `encryptedSharedPreferences` в `AndroidOptions` **удалён**. Плагин использует собственную реализацию поверх **Android Keystore** (обёртка ключей RSA-OAEP + шифрование данных AES-GCM) и требует `minSdk` ≥ 23/24 (совместимо с Flutter 3.47.x).

### `allowBackup`, `dataExtractionRules` и `resetOnError` vs потеря данных
1. **Проблема Android Auto Backup и D2D-переноса** ([Android Auto Backup](https://developer.android.com/identity/data/autobackup)):
   - ключи Android Keystore аппаратно привязаны к конкретному устройству и **никогда не бэкапятся**;
   - если файл настроек `flutter_secure_storage` восстановился на новом устройстве, расшифровка гарантированно падает (`AEADBadTagException` / `GeneralSecurityException`).
   - **Нюанс FitStreak:** в [`AndroidManifest.xml:12`](../../android/app/src/main/AndroidManifest.xml#L12) уже задан `android:allowBackup="false"`, но для Android 12+ (`targetSdk = 36`) этого недостаточно для контроля Device-to-Device (D2D) переноса. Следует добавить `android:dataExtractionRules="@xml/data_extraction_rules"` с явным `<exclude>` для `FlutterSecureStorage.xml` и файлов зашифрованного Hive-бокса (либо хранить чувствительные файлы в `noBackupFilesDir`).
2. **Ловушка `resetOnError: true`:**
   - в современных версиях `flutter_secure_storage` `resetOnError` по умолчанию равен `true`: при любой ошибке расшифровки плагин **полностью стирает** сохранённые значения (включая ключ Hive!), чтобы избежать бесконечных крашей на старте;
   - если ключ Hive потерян, старый зашифрованный `fitstreak_box` становится **нечитаемым навсегда**. Поэтому:
     - нельзя blindly генерировать новый ключ поверх существующего зашифрованного файла бокса без явной политики восстановления (восстановить из облака `users/{uid}` при входе, либо показать безопасный сброс);
     - стоит использовать `migrateWithBackup: true` (при миграциях внутри `flutter_secure_storage`), чтобы защититься от обрыва процесса посередине записи.

### Миграция существующего незашифрованного `fitstreak_box`
Hive **не поддерживает** шифрование уже существующего открытого бокса на месте. Безопасный алгоритм:
1. Открыть существующий незашифрованный `fitstreak_box` (если `await Hive.boxExists('fitstreak_box')`).
2. Получить/создать ключ в `flutter_secure_storage` и открыть **новый** зашифрованный бокс (например, `fitstreak_secure_box`) с `HiveAesCipher(key)`.
3. Только если целевой бокс пуст / нет маркера завершения миграции — скопировать записи (`putAll(oldBox.toMap())`), записать маркер успешной миграции и перепроверить чтение ключевой записи (`fitstreak_data`).
4. Закрыть и удалить старый незашифрованный файл (`Hive.deleteBoxFromDisk('fitstreak_box')`).
5. **Архитектурная рекомендация для FitStreak:** прежде чем шифровать весь `fitstreak_box`, целесообразно **разделить данные**:
   - некритичные флаги UI (`disclaimer_accepted`, `onboarding_completed`, тема/локаль) оставить в обычном боксе — их потеря при сбое Keystore не сломает UX;
   - чувствительные пользовательские/сессионные данные (например, локальный кэш `pending_sync_ops`, `fitstreak_data`, `owner_uid`) выносить в отдельный зашифрованный бокс только при наличии чёткой стратегии восстановления из облака (чтобы пользователь без аккаунта не потерял 100-дневный стрик из-за OEM-бага Android Keystore).

---

## 6. Конкретные рекомендации для FitStreak

### Этап A — Spark mode (сейчас, v2.0)
1. **Изолировать `FirebaseAppCheck.instance.activate()`** в [`lib/main.dart`](../../lib/main.dart#L111-L116): отдельный `try/catch` + `ErrorReporter.record`, чтобы ошибка на non-GMS не отключала `RemoteConfigService.init()`. Рассмотреть включение `playIntegrity` только при `StoreConfig.isGooglePlay` (или после проверки GMS).
2. **Оставить App Check в режиме Unenforced** для Firestore в Firebase Console; добавить SHA-256 всех каналов распространения (Google Play App Signing, upload key, RuStore).
3. **Добавить `signInAnonymously()` и `Email/Password` + `linkWithCredential()`** в [`lib/services/auth_service.dart`](../../lib/services/auth_service.dart):
   - на RuStore / AppGallery / non-GMS скрывать кнопку Google Sign-In;
   - предлагать привязку Email/Password поверх анонимного `uid` (через `linkWithCredential`) для сохранения прогресса, `owner_uid` и подписки без миграции;
   - расширить `deleteAccount()` веткой повторной аутентификации для `EmailAuthProvider` и безопасным UX для анонимных аккаунтов;
   - корректно обрабатывать обобщённые ошибки из-за Email Enumeration Protection.
4. **Отложить VK ID до этапа Blaze** (не пытаться хранить секреты VK ID на клиенте и не поднимать отдельный OIDC-брокер ради 50 бесплатных MAU).
5. **Подготовить `AndroidManifest.xml` для Android 12+:** добавить `android:dataExtractionRules` с исключением файлов `flutter_secure_storage` и зашифрованного Hive-бокса.
6. **Осторожный подход к `HiveAesCipher`:** если шифрование включается в v2.0, вынести его в отдельный бокс с атомарной миграцией, `ErrorReporter.record` и явной обработкой потери ключа Keystore (не затирать локальный прогресс молча).

### Этап B — Blaze mode (будущая миграция на Cloud Functions)
1. **Подключить VK ID через Custom Tokens:** Cloud Functions 2nd gen обменивает `code`/`code_verifier`/`device_id` через `id.vk.ru/oauth2/auth`, хранит связку `vk_links/{vkUserId} -> firebaseUid` (поддерживая линкинг к существующему анонимному `uid`), выдаёт `createCustomToken` с ролью `roles/iam.serviceAccountTokenCreator`.
2. **Защита от накруток:** перенести запись экономики в Cloud Functions и закрыть клиентскую запись в `firestore.rules` (обновление `serverEconomyFields` только сервером).
3. **App Check для non-GMS:** перед включением Enforcement на Firestore/Functions внедрить **Custom App Check Provider** (например, HMS Safety Detect для AppGallery + альтернативную аттестацию/валидацию для RuStore). До этого держать non-GMS трафик совместимым.
4. **Удаление аккаунтов через Admin SDK:** вынести удаление профиля/Auth-аккаунта на серверную функцию (убирает ограничение `requires-recent-login` для VK ID / анонимных пользователей).
5. **Опционально в `firestore.rules`:** ограничить запись в `/leaderboard/{userId}` только для не-анонимных пользователей (`request.auth.token.firebase.sign_in_provider != 'anonymous'`).

---

## 7. Первоисточники

- Firebase — зависимости от Google Play Services: https://firebase.google.com/docs/android/android-play-services
- Firebase Blog — отвязка `firebase-auth` от Play Services: https://firebase.blog/posts/2020/11/firebase-auth-no-longer-depends-on-play-services
- Firebase Auth — Anonymous Authentication (Android): https://firebase.google.com/docs/auth/android/anonymous-auth
- Firebase Auth — Password Authentication (Android): https://firebase.google.com/docs/auth/android/password-auth
- Firebase Auth — Link Multiple Auth Providers (Android): https://firebase.google.com/docs/auth/android/account-linking
- Firebase Auth — Manage Users (reauthenticate / delete): https://firebase.google.com/docs/auth/android/manage-users
- Firebase Auth — Create Custom Tokens (Admin SDK & IAM): https://firebase.google.com/docs/auth/admin/create-custom-tokens
- Firebase Auth — Email Enumeration Protection: https://firebase.google.com/docs/auth/android/email-enumeration-protection
- Firebase Auth — OpenID Connect (Identity Platform): https://firebase.google.com/docs/auth/web/openid-connect
- Firebase App Check — Play Integrity Provider (Android): https://firebase.google.com/docs/app-check/android/play-integrity-provider
- Firebase App Check — Implement a Custom Provider (Android): https://firebase.google.com/docs/app-check/android/custom-provider
- Firebase App Check — Enable Enforcement: https://firebase.google.com/docs/app-check/enable-enforcement
- Firebase Pricing (Spark / Blaze, Cloud Functions, Identity Platform MAU): https://firebase.google.com/docs/pricing
- VK ID — `vkid_flutter_sdk` на pub.dev: https://pub.dev/packages/vkid_flutter_sdk
- VK ID — `VKCOM/vkid-android-sdk` на GitHub: https://github.com/VKCOM/vkid-android-sdk
- VK ID — описание API (OAuth 2.1, PKCE, `/oauth2/auth`, `/oauth2/user_info`): https://id.vk.ru/about/business/go/docs/ru/vkid/latest/vk-id/connection/api-integration/api-description
- Android Developers — Auto Backup & `dataExtractionRules`: https://developer.android.com/identity/data/autobackup
- `flutter_secure_storage` на pub.dev (AndroidOptions, v10+ миграция): https://pub.dev/packages/flutter_secure_storage
- Hive (`hivedb/hive`) — Encrypted Box (`HiveAesCipher`): https://github.com/hivedb/hive
