# Исследование: динамическая смена иконки Android (`activity-alias`) и надёжное фоновое обновление виджетов

> **Статус:** research-заметка к Wayfinder-тикету `#17` (блокирует `#20`).  
> **Связанный стек FitStreak:** Flutter `3.47.x`, `compileSdk = 36` / `targetSdk = 36` (Android 16), флейворы `googlePlay` и `rustore`, `home_widget: ^0.10.0`, `flutter_local_notifications: ^17.2.2`.  
> **Метод:** анализ первичных источников (документация Android Developers, Google Issue Tracker, политики сторов, исходный код установленного `home_widget-0.10.0`) и аудит текущего кода FitStreak.

---

## Резюме (TL;DR)

1. **Динамическая смена иконки через `<activity-alias>` + `PackageManager.setComponentEnabledSetting()`** официально не оформлена в Android как отдельный API для «иконок на лету» — это трюк над подсистемой компонентов. Он работает на Android 12–16, но **принципиально ненадёжен на OEM-лаунчерах** (Samsung One UI, Xiaomi HyperOS/MIUI, Huawei EMUI) и может **убивать процесс даже с `DONT_KILL_APP`**, выкидывать ярлык из папок и рассинхронизировать иконку в *App Info* и *Recents*. **Для FitStreak:** допускать **только как добровольный (opt-in) выбор пользователя в настройках**, никогда не менять иконку автоматически из фона (по стрику/времени/ивентам) — это одновременно защищает от багов лаунчеров и от отклонения в сторах (Google Play, RuStore, Galaxy Store, AppGallery).
2. **Текущая схема виджета FitStreak гарантированно устаревает:** `FitStreakWidget.kt` лишь читает готовый PNG `widget_image`, который рендерит Flutter (`HomeWidget.renderFlutterWidget`) **только** внутри `ref.listen` в `HomeScreen.build`. Без открытия приложения виджет не переключится ни в 19:00 («Вечер — успей закрыть день!»), ни в полночь, а до первого запуска останется пустым. Более того, `Size(800, 400)` без явного `pixelRatio` на экране 3× даёт `2400×1200` ARGB_8888 ≈ **11.5 МБ** на один bitmap, что опасно близко к системному лимиту `RemoteViews` (`6 × W × H` байт).
3. **Надёжное обновление виджета в Doze без `SCHEDULE_EXACT_ALARM`:** перевести `FitStreakWidget` на **нативный XML `RemoteViews`** (читать компактный JSON из `SharedPreferences`, сохраняемый Flutter через `HomeWidget.saveWidgetData`, и вычислять `isDoneToday`, `isEveningUrgent >= 19:00` и активный день недели прямо в Kotlin), а триггерами назначить комбинацию **`AlarmManager.setAndAllowWhileIdle` (inexact, без спецразрешений)** + **`WorkManager` (подстраховка)** + статический `BroadcastReceiver` на `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `TIME_SET`, `TIMEZONE_CHANGED`, `DATE_CHANGED`. Уже установленный `home_widget: ^0.10.0` содержит готовый `HomeWidgetScheduler`, но требует явной регистрации ресивера и отдельного обработчика смены даты/часового пояса.

---

## Аудит текущего состояния FitStreak

| Файл | Текущая реализация | Выявленный риск / баг |
| :--- | :--- | :--- |
| [AndroidManifest.xml](../../android/app/src/main/AndroidManifest.xml) | `MAIN`/`LAUNCHER` висит напрямую на `.MainActivity` (L38–L55). `FitStreakWidget` слушает только `APPWIDGET_UPDATE` (L15–L24). `allowBackup="false"`. | При внедрении `<activity-alias>` нужно аккуратно мигрировать существующие установки, иначе исчезнет закреплённый ярлык. Ресивер виджета не получает `BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`, `DATE_CHANGED`, `MY_PACKAGE_REPLACED`. |
| [rustore/AndroidManifest.xml](../../android/app/src/rustore/AndroidManifest.xml) | `intent-filter` для `VIEW` + `fitstreakpay://` привязан к `.MainActivity` через `tools:node="merge"`. | При переносе `LAUNCHER` на `<activity-alias>` сам `.MainActivity` обязан оставаться `android:exported="true"`, чтобы callback RuStore Pay продолжил работать. |
| [ic_launcher.xml](../../android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml) | Содержит `<background>` и `<foreground>`, но **нет `<monochrome>`**. | На Android 13+ themed icons отображаются без авторского силуэта (а на Android 16 QPR система применяет авто-тинирование к иконкам без `<monochrome>`). |
| [FitStreakWidget.kt](../../android/app/src/main/kotlin/com/fitstreak/app/FitStreakWidget.kt) | `BitmapFactory.decodeFile(imagePath)` без `inSampleSize`, без native fallback, `e.printStackTrace()`. `PendingIntent` ведёт явно на `MainActivity::class.java`. | Пустой виджет, если добавлен до первого открытия приложения или после очистки данных. Риск OOM/превышения лимита `RemoteViews` при большом PNG. Плюс: явный `MainActivity::class.java` **устойчив** к смене launcher-алиаса. |
| [widget_layout.xml](../../android/app/src/main/res/layout/widget_layout.xml) | Один `ImageView` (`match_parent`, `scaleType="fitCenter"`). | Нет текста-заглушки, нет тёмной/светлой системной темы, нет адаптации под 2×2. |
| [fitstreak_widget_info.xml](../../android/app/src/main/res/xml/fitstreak_widget_info.xml) | `minWidth="110dp"`, `minHeight="110dp"` (≈2×2), `updatePeriodMillis="86400000"` (24 ч). Нет `targetCellWidth`, `targetCellHeight`, `maxResizeWidth`, `previewLayout`, `description`. | Соотношение сторон 2:1 (`800×400`) внутри 2×2 сжимается в тонкую полоску. `updatePeriodMillis=24ч` срабатывает в произвольный момент и не перерисовывает Flutter PNG. |
| [home_screen.dart](../../lib/screens/home_screen.dart) (L536–L580) | `HomeWidget.renderFlutterWidget(..., logicalSize: Size(800, 400), key: 'widget_image')` без `pixelRatio`, вызывается только в `ref.listen`. | (1) Не обновляется при старте без изменения полей; (2) `select(...)` пропускает `lastCompletionDate`, `weeklyXp`, `workoutsTarget`; (3) `themeModeProvider` проверяет `nextMode == ThemeMode.dark`, игнорируя `ThemeMode.system`; (4) `catchError` пишет голый `debugPrint` вместо `ErrorReporter.record`; (5) `pixelRatio` берётся из `implicitView.devicePixelRatio` → огромный PNG на 3×/4× экранах. |
| [widget_ui.dart](../../lib/widgets/widget_ui.dart) | `isEveningUrgent = !ctaDone && now.hour >= 19` считается только в момент Flutter-рендера. В `_fallbackCompletedWeekDayIndices` используется локальный `DateTime(y, m, d)` вместо `DateTime.utc`. | Вечерний CTA и сброс «Готово» в полночь не сработают без запуска приложения. Незначительный DST-риск при разнице дат. |
| [notification_service_stub.dart](../../lib/services/notification_service_stub.dart) (L194–L196) | Осознанно использует `AndroidScheduleMode.inexactAllowWhileIdle`, не запрашивая `SCHEDULE_EXACT_ALARM`. | Правильное решение для модерации Google Play фитнес-приложения; архитектура виджетов должна следовать этому же принципу. |
| [build.gradle.kts](../../android/app/build.gradle.kts) | `compileSdk = 36`, `targetSdk = 36`, флейворы `googlePlay` и `rustore`. | Подпадает под все ограничения Android 12–16 (отказ `SCHEDULE_EXACT_ALARM` по умолчанию, строгие фоновые ограничения, подготовка к API 37). |

---

## Часть 1. Динамическая смена иконки Android (`<activity-alias>`)

### 1.1. Обязательные правила манифеста и `PackageManager`

Официальная документация [`<activity-alias>`](https://developer.android.com/guide/topics/manifest/activity-alias-element) и [`PackageManager.setComponentEnabledSetting`](https://developer.android.com/reference/android/content/pm/PackageManager#setComponentEnabledSetting(android.content.ComponentName,%20int,%20int)) задаёт строгий контракт:

- **Базовый `Activity` без `LAUNCHER`-фильтра:** `<intent-filter>` с `android.intent.action.MAIN` и `android.intent.category.LAUNCHER` переносится на `<activity-alias>`. Сам `.MainActivity` объявляется **раньше** всех алиасов в `<application>` и остаётся с `android:exported="true"` (чтобы работали явные `Intent`, `PendingIntent` виджета и `VIEW`-схема `fitstreakpay://` во флейворе `rustore`).
- **Атрибуты алиаса:** `android:name` (уникальное имя, класса Kotlin создавать не нужно), `android:targetActivity=".MainActivity"`, `android:icon`, `android:roundIcon`, `android:label` (переопределяют значения целевой Activity), `android:enabled` (`true` только у **одного** алиаса по умолчанию, у остальных `false`), `android:exported="true"` (обязательно для компонентов с `<intent-filter>` на Android 12+).
- **Порядок переключения:** всегда **сначала включать новый алиас** (`COMPONENT_ENABLED_STATE_ENABLED`), и **только затем выключать старый** (`COMPONENT_ENABLED_STATE_DISABLED`). Обратный порядок на мгновение оставляет пакет без единой точки входа `LAUNCHER`, что провоцирует удаление ярлыка или падение лаунчера.
- **Один активный алиас:** если случайно оставить включёнными два `LAUNCHER`-алиаса, в меню приложений появятся две иконки. Состояние нужно сохранять и сверять в `SharedPreferences` / Hive (учитывая сценарий обновления приложения с новой иконкой).
- **Флаг [`PackageManager.DONT_KILL_APP`](https://developer.android.com/reference/android/content/pm/PackageManager#DONT_KILL_APP):** просит систему не убивать Linux-процесс приложения немедленно. **Важный нюанс:** документация и реальные отчёты в Google Issue Tracker ([#37070733](https://issuetracker.google.com/issues/37070733)) подтверждают, что отключение **текущего активного** компонента (или смена его состояния) всё равно может завершить текущий task / Activity или привести к убийству процесса при обновлении лаунчера и кэша `PackageManager`.

### 1.2. Что ломается при смене алиаса (deep links, ярлыки, виджеты, миграция)

| Точка входа | Риск при переключении `<activity-alias>` | Как защитить в FitStreak |
| :--- | :--- | :--- |
| **Существующие установки (миграция)** | Если в v1.x `MAIN/LAUNCHER` был на `.MainActivity`, а в v2.0 переехал на `.MainActivityDefault`, у части пользователей исчезнет ярлык с рабочего стола. | Вариант А (безопасный): оставить имя **дефолтного** алиаса совпадающим с прежним классом нельзя — `<activity-alias>` не может иметь имя существующего класса `Activity`. Значит, при переходе нужно либо сохранить `.MainActivity` как неизменяемый `LAUNCHER` (без динамической смены), либо заложить разовый UX-онбординг/уведомление об обновлении ярлыка на v2.0. |
| **Widget `PendingIntent`** | Если `PendingIntent` указывает на выключенный алиас — клик по виджету кидает `ActivityNotFoundException` или тихо не работает. | `FitStreakWidget.kt` уже использует явный `MainActivity::class.java` через `HomeWidgetLaunchIntent.getActivity(...)` — **не ломается** при смене алиаса! Продолжать целиться только в `.MainActivity`. |
| **Deep links (`fitstreak://`, `fitstreakpay://`)** | Если `VIEW`-фильтр перенести на алиас и потом выключить его — callback оплаты RuStore Pay или ссылки сломаются. | Держать все `VIEW`-фильтры (включая `fitstreakpay` в `rustore/AndroidManifest.xml`) и `notification` intents строго на `.MainActivity`, **не** на алиасах. |
| **Pinned Shortcuts (`ShortcutManagerCompat`)** | Закреплённый пользователем ярлык привязывается к конкретному `ComponentName` или `MAIN`-компоненту. | Указывать целевым `Intent` для shortcut явный `.MainActivity` с `ACTION_VIEW` (а не активный алиас). |
| **Recents / App Info** | Рассинхронизация иконки и названия между рабочим столом, меню «О приложении» (App Info) и списком недавних приложений ([#279505991](https://issuetracker.google.com/issues/279505991)). | С этим нужно смириться как с известным ограничением платформы: App Info показывает `android:icon` из `<application>`, а не активного алиаса, до перезапуска или вообще всегда. |

### 1.3. Поведение и баги OEM-лаунчеров

Android не стандартизирует реакцию сторонних лаунчеров на смену `LAUNCHER`-алиаса. Практическое поведение по оболочкам:

| Лаунчер / OEM | Наблюдаемые проблемы при смене `<activity-alias>` | Смягчение |
| :--- | :--- | :--- |
| **Samsung One UI Home** | Агрессивно кэширует базу ярлыков и содержимое папок. При смене алиаса иконка может **исчезнуть из папки** или превратиться в пустую/старую плитку до перезагрузки лаунчера; обновление визуала часто происходит с задержкой. | Не менять иконку часто/автоматически. Предупреждать пользователя в UI («Иконка обновится за пару секунд; если она была в папке, может понадобиться вернуть её обратно»). |
| **Xiaomi HyperOS / MIUI** | Часто закрывает/перезапускает процесс даже с `DONT_KILL_APP`, задерживает перерисовку на 5–30 сек, иногда **выбрасывает иконку из папки** или сбрасывает позицию на рабочем столе (переносит на последний экран как «новое приложение»). | Обязательно показывать явное подтверждение перед сменой, сохранять черновик/состояние пользователя до вызова `setComponentEnabledSetting`. |
| **Pixel Launcher (AOSP)** | Относительно стабильно обновляет иконку в течение нескольких секунд, но и здесь возникает рассинхрон с *App Info* ([#279505991](https://issuetracker.google.com/issues/279505991)) и возможен перезапуск Activity при выключении активного компонента ([#37070733](https://issuetracker.google.com/issues/37070733)). | Включать новый алиас до отключения старого, всегда целиться явными `Intent` в `.MainActivity`. |
| **Huawei EMUI / HarmonyOS** | Кэш рабочего стола обновляется нестабильно, возможны дубликаты или пропажа ярлыка до переиндексации. Кроме того, AppGallery отдельно регламентирует динамическую смену иконок (см. раздел 1.6). | Для AppGallery не полагаться на скрытое переключение; использовать только opt-in или официальный сервис AppGallery, если приложение будет публиковаться там. |

### 1.4. Когда переключать: foreground vs `onStop()` vs фон (Android 12–16)

На Android 12–16 (включая [`targetSdk = 36` / Android 16](https://developer.android.com/about/versions/16/behavior-changes-16)) фоновые ограничения стали заметно жёстче:

- **Смена из фона (WorkManager / push / полночь):** **категорически не рекомендуется** для FitStreak. Помимо риска внезапного убийства процесса, пропажи ярлыков и негативных отзывов, автоматическая подмена иконки без действия пользователя прямо попадает под риск нарушений политик сторов (см. 1.6).
- **Смена в `onStop()`:** компромиссный паттерн (отложить вызов `setComponentEnabledSetting` до ухода приложения в фон, чтобы пользователь не видел закрытия экрана). **Но** на Android 14–16 процесс в cached-состоянии может быть заморожен или убит LMK до/во время IPC к `IPackageManager`, оставив приложение с двумя включёнными (или выключенными) алиасами. Если всё-таки использовать отложенную смену — переключение должно быть **атомарным идемпотентным шагом** (читать целевой алиас из `SharedPreferences`, гарантировать ровно один `ENABLED` при следующем старте в `Application.onCreate`).
- **Смена по явному действию пользователя в foreground:** самый предсказуемый вариант для Android 12–16 — вызывать по кнопке «Применить иконку» с честным диалогом («Приложение может на секунду перезапуститься, а ярлык на рабочем столе обновится за несколько секунд»). Обернуть в `try/catch` и логировать ошибки через `ErrorReporter.record`.

### 1.5. Adaptive Icons и Monochrome (Themed Icons) на Android 13–16

Согласно официальному руководству по [Adaptive Icons](https://developer.android.com/develop/ui/views/launch/icon_design_adaptive) (и [Compose-версии](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive)):

- С **Android 13 (API 33)** поддерживается слой `<monochrome>` внутри `<adaptive-icon>` — без него иконка выбивается из палитры Material You, когда пользователь включает тематические иконки.
- В **Android 16** расширяется автоматическое динамическое тонирование иконок без `<monochrome>` — чтобы контролировать узнаваемость бренда FitStreak, нужно добавить собственный одноцветный векторный силуэт (холст `108×108 dp`, безопасная зона `72×72 dp` в центре) во **все** `ic_launcher*.xml` (и в `roundIcon`, если он задан).
- Каждый `<activity-alias>` для динамической иконки должен указывать на полноценный `<adaptive-icon>` со всеми тремя слоями (`<background>`, `<foreground>`, `<monochrome>`).

### 1.6. Требования магазинов приложений

| Магазин | Позиция по динамической смене иконки (`<activity-alias>`) | Практический вердикт для FitStreak |
| :--- | :--- | :--- |
| **Google Play** | Политика [Deceptive Behavior / Misleading Claims](https://play.google/developer-content-policy/) ([Справка Play Console](https://support.google.com/googleplay/android-developer/answer/17006354?hl=en)) запрещает скрывать приложение, вводить в заблуждение, имитировать системные/чужие иконки и менять поведение/ярлыки без прозрачного согласия пользователя. Дефолтная иконка в APK должна совпадать с карточкой в сторе. | **Безопасно**, только если: (1) дефолтный алиас совпадает с иконкой в Play Store; (2) смена происходит **строго по выбору пользователя** в настройках; (3) иконки остаются узнаваемо «FitStreak» (например, классический, «Золотой стрик», тёмный/светлый), без имитации уведомлений/системных иконок. |
| **RuStore** | [Требования к карточке и модерации](https://www.rustore.ru/developer/blog/kartochka-prilozheniya-v-rustore-chto-proverit-pered-moderaciej) ([справка разработчикам](https://www.rustore.ru/help/developers)): иконка в карточке (512×512 PNG/JPG, без прозрачного контура) должна строго совпадать с установленной иконкой; запрещены фейковые бейджи «непрочитанных сообщений» и кликбейт. | **Нельзя** менять иконку на вариант с нарисованным красным кружком/счётчиком или автоматически маскировать приложение. Пользовательская тема иконки в настройках при совпадающем дефолте допустима. |
| **Samsung Galaxy Store** | [Self-Check List](https://developer.samsung.com/galaxy-store/self-check-list-galaxy.html): иконка 512×512 PNG (≤1 МБ) в Seller Portal должна точно совпадать с бинарником на устройстве; ручная проверка строже, чем в Google Play. | Высокий риск отказа при агрессивной авто-смене или несоответствии дефолтной иконки. Opt-in кастомизация с совпадением дефолта безопаснее. |
| **Huawei AppGallery** | [App Icon Configuration Best Practices](https://developer.huawei.com/consumer/en/doc/best-practices/bpta-app-icon-configuration/): дефолтные ресурсы должны соответствовать метаданным AppGallery Connect; для динамических/праздничных иконок Huawei продвигает официальный **Icon Management Service**. | Не включать `activity-alias` переключение в сборках для AppGallery без согласования; если потребуется динамика — проверять официальный сервис Huawei. |

> **Вывод для FitStreak:** от идеи «автоматически менять иконку по состоянию стрика (огонь / тревога / замёрз) из фона» стоит **отказаться** — риски (сломанные папки на Samsung/Xiaomi, убийство процесса, реджекты в сторах) кратно превышают пользу. Ту же задачу (живое визуальное давление стрика) **полностью, безопасно и без единого бага лаунчера решает Home Screen Widget**. Динамические иконки оставить только как **награду / кастомизацию в настройках (opt-in)** на v2.x.

---

## Часть 2. Надёжное фоновое обновление Android Home Screen Widgets

### 2.1. Почему `updatePeriodMillis` и текущий `FitStreakWidget` не справляются

- По официальной документации [App Widgets Overview](https://developer.android.com/develop/ui/views/appwidgets/overview), минимальный интервал `android:updatePeriodMillis` — **30 минут (`1 800 000` мс)**; меньшие значения система игнорирует.
- В режиме [Doze и App Standby](https://developer.android.com/training/monitoring-device-state/doze-standby) периодические запросы `updatePeriodMillis` и стандартные фоновые задачи откладываются до maintenance windows.
- В FitStreak сейчас задано `updatePeriodMillis="86400000"` (24 ч) — оно **не привязано к полуночи** (тикает примерно от момента добавления виджета/загрузки), а главное — `onUpdate()` в [FitStreakWidget.kt](../../android/app/src/main/kotlin/com/fitstreak/app/FitStreakWidget.kt) **не знает текущее время** и просто перечитывает статичный PNG `widget_image`, сгенерированный при последнем открытии `HomeScreen`.

### 2.2. Что уже умеет установленный `home_widget: ^0.10.0` (проверено по исходникам)

По исходникам пакета `home_widget-0.10.0` ([pub.dev](https://pub.dev/packages/home_widget), [GitHub](https://github.com/ABausG/home_widget)):

- **`HomeWidget.scheduleWidgetUpdates(List<DateTime> updateTimes, ...)`** — встроенный планировщик (`HomeWidgetScheduler.kt`). Сохраняет отсортированный список UTC epoch millis в `SharedPreferences` и **всегда держит ровно один активный `AlarmManager`-будильник** на ближайшее будущее время.
- **Поведение без `SCHEDULE_EXACT_ALARM`:** на Android 12+ (`Build.VERSION_CODES.S`) проверяет `alarmManager.canScheduleExactAlarms()`. Если разрешения нет (как в FitStreak!), **автоматически деградирует к `alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, ...)`** — Doze-дружественно, без исключений и без лишних разрешений!
- **Чего `home_widget` НЕ делает автоматически (важно!):**
  1. `HomeWidgetScheduledUpdateReceiver` **не объявлен** в манифесте плагина — приложение обязано само добавить его с `RECEIVE_BOOT_COMPLETED`, `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED` и `ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED`.
  2. Ресивер **не слушает** `TIME_SET` (`ACTION_TIME_CHANGED`), `TIMEZONE_CHANGED` и `DATE_CHANGED`. Как прямо предупреждает DartDoc `scheduleWidgetUpdates`, переданные `DateTime` — это абсолютные UTC-метки, поэтому смена часового пояса или DST сдвигает локальный «19:00 / 00:00», пока приложение не пересчитает расписание.
  3. **Критично:** `HomeWidgetScheduledUpdateReceiver` отправляет только `ACTION_APPWIDGET_UPDATE` в `FitStreakWidget` — **он НЕ запускает Flutter и НЕ перерисовывает `widget_image` PNG**.
  4. *Примечание о неточности в DartDoc `home_widget-0.10.0` (`lib/src/home_widget.dart`):* комментарий к `canScheduleExactWidgetUpdates()` ошибочно утверждает, что `SCHEDULE_EXACT_ALARM` «granted by default on Android 13+». По первичной документации Android 14 ([Changes to `SCHEDULE_EXACT_ALARM`](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms)), для **новых установок приложений с `targetSdk >= 33` это разрешение запрещено по умолчанию (denied by default)**!
- **`HomeWidgetBackgroundWorker.kt`** (используется для интерактивных кликов через `registerInteractivityCallback`) запускает полноценный headless `FlutterEngine` через `OneTimeWorkRequest`. Это **тяжело** по памяти/батарее для регулярных обновлений по расписанию (и может быть убито в фоне на агрессивных OEM-прошивках), поэтому для показа стрика/даты на виджете это избыточно.

### 2.3. Сравнение механизмов обновления в полночь и вечером (Doze)

| Механизм | Точность в полночь / 19:00 | Поведение в Doze | Нужны спецразрешения? | Выживает после reboot / обновления? | Роль в FitStreak |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `updatePeriodMillis` (мин. 30 мин) | Нет (плавающий сдвиг) | Откладывается | Нет | Да | Поставить `0` (отключить) и управлять явно. |
| [`AlarmManager.setExactAndAllowWhileIdle`](https://developer.android.com/develop/background-work/services/alarms/schedule) | Точно (±сек) | Будит Doze (не чаще ~1 раз / 9 мин) | Да: [`SCHEDULE_EXACT_ALARM`](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms) (denied by default на API 33+!) или `USE_EXACT_ALARM` (только будильники/календари — риск реджекта GP) | Нет (переставлять по `BOOT_COMPLETED` / `MY_PACKAGE_REPLACED`) | **Не использовать** (FitStreak сознательно избегает `SCHEDULE_EXACT_ALARM`). |
| [`AlarmManager.setAndAllowWhileIdle`](https://developer.android.com/reference/android/app/AlarmManager) / `setWindow` | Обычно ±несколько минут (до ~9–15 мин в глубоком Doze) | Пробуждает даже в Doze (rate-limit ~9 мин) | **Нет** | Нет (нужен `BOOT_COMPLETED` / `MY_PACKAGE_REPLACED`) | **Основной триггер** для «00:01» и «19:00» (идеально совпадает с `HomeWidgetScheduler` и логикой уведомлений FitStreak). |
| [`AlarmManager.setInexactRepeating`](https://developer.android.com/reference/android/app/AlarmManager) | Неточно (батчинг до ~час) | Откладывается до окна Doze | **Нет** | Нет | Слабее `setAndAllowWhileIdle` для перехода через полночь. |
| [`WorkManager` (`PeriodicWorkRequest` ≥ 15 мин)](https://developer.android.com/reference/androidx/work/PeriodicWorkRequest) | Нет (минимальный шаг 15 мин, гибкое окно) | Уважает Doze, запускается в maintenance windows | **Нет** | **Да** (хранится в SQLite `WorkManager`) | **Страховочный механизм** (например, catch-up проверка каждые 6 часов или `OneTimeWorkRequest` с [`setExpedited`](https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work) по необходимости). |

### 2.4. Системные Broadcast-события (Android 8+ ограничения)

Согласно [Implicit Broadcast Exceptions](https://developer.android.com/develop/background-work/background-tasks/broadcasts/broadcast-exceptions), статическая регистрация в `AndroidManifest.xml` **разрешена** для всех критичных для виджета временных событий:

- `android.intent.action.BOOT_COMPLETED` — **разрешено** (требуется `RECEIVE_BOOT_COMPLETED`, уже есть в `AndroidManifest.xml` FitStreak). Восстанавливает будильники и перерисовывает виджет после перезагрузки.
- `android.intent.action.MY_PACKAGE_REPLACED` — **разрешено** (доставляется только вашему пакету). Переставляет будильники и обновляет виджет после обновления из стора.
- `android.intent.action.TIME_SET` (`Intent.ACTION_TIME_CHANGED`) — **исключение** из запрета implicit broadcasts. Пересчёт «сегодня/вчера/вечер» при ручной смене времени.
- `android.intent.action.TIMEZONE_CHANGED` — **исключение**. Пересчёт локальной полуночи и 19:00 при перелёте/смене пояса.
- `android.intent.action.DATE_CHANGED` — системный сигнал смены календарного дня; дополнительно подстраховывает `AlarmManager` на границе суток (на некоторых OEM может не приходить в глубоком Doze, поэтому полагаться **только** на него нельзя!).

### 2.5. Сравнение подходов к рендерингу: Flutter PNG vs Headless vs Нативный `RemoteViews`

| Критерий | Текущий `renderFlutterWidget` PNG | Headless Flutter (`WorkManager` + `FlutterEngine`) | Нативный XML `RemoteViews` (рекомендуется) |
| :--- | :--- | :--- | :--- |
| Обновление в полночь / 19:00 без открытия приложения | **Нет** (показывает вчерашний PNG) | Да, но дорого и хрупко | **Да, мгновенно (<10 мс)** в `BroadcastReceiver` |
| Пустой виджет до первого открытия app | **Да** (белая/прозрачная пустота) | Да | **Нет** (показывает дефолтный аккуратный state / CTA) |
| Память `RemoteViews` | Риск (`Size(800,400)` × 3× DPR ≈ 11.5 МБ!) | Тот же риск + RAM под `FlutterEngine` (~40–80 МБ) | **Крошечная** (десятки КБ, 0 больших bitmap) |
| Адаптация Light / Dark темы | Зависит от последнего открытия Flutter | Да | **Нативная** (`res/values` + `res/values-night`) |
| Адаптивные размеры (2×2 и 4×2) | Плохо (2:1 PNG сжимается в 2×2) | Нужно рендерить 2 PNG | **Нативно** (два XML-макета + `OPTION_APPWIDGET_MIN_WIDTH` или `RemoteViews(Map<SizeF, RemoteViews>)` на API 31+) |
| Сложность поддержки | Низкая | Высокая | Средняя (1–2 простых XML + ~120 строк Kotlin) |

> **Формула лимита памяти `RemoteViews`** (см. [`AppWidgetManager.updateAppWidget`](https://developer.android.com/reference/android/appwidget/AppWidgetManager#updateAppWidget(int,%20android.widget.RemoteViews)) и [Android Bitmap Memory](https://developer.android.com/topic/performance/memory/bitmaps)):  
> суммарный объём несжатых bitmap в одном `RemoteViews` не должен превышать **`1.5 × screenWidth × screenHeight × 4 = 6 × W × H` байт**.  
> На аппаратах с таргетом API 36 и ниже это логируется предупреждением; **начиная с API 37** `updateAppWidget()` бросает фатальный `IllegalArgumentException: RemoteViews for widget update exceeds maximum bitmap memory usage`. Кроме того, **нельзя** обновлять bitmap через `partiallyUpdateAppWidget()` — `system_server` удерживает старые аллокации в памяти, пока не придёт полный `updateAppWidget()`.  
> В текущем FitStreak `logicalSize: Size(800, 400)` без явного `pixelRatio` на экране 1080×2400 (`DPR ≈ 2.75–3.0`): `2400 × 1200 × 4 = 11.52 МБ`, при бюджете `6 × 1080 × 2400 ≈ 15.55 МБ`! Один-два ресайза, виджет в нескольких вариантах или 4K/большой шрифт — и лимит превышен. Если где-то и оставлять PNG, обязательно задавать `pixelRatio: 1.0` (или `1.5`) и декодировать с `BitmapFactory.Options().inSampleSize`.

### 2.6. Адаптивные размеры и превью (Android 12–16)

Согласно [Enhance your widget](https://developer.android.com/develop/ui/views/appwidgets/enhance), [Widget Layouts](https://developer.android.com/develop/ui/views/appwidgets/layouts), [AppWidgetProviderInfo](https://developer.android.com/reference/android/appwidget/AppWidgetProviderInfo) и [Widget Previews](https://developer.android.com/develop/ui/views/appwidgets/previews):

- **Android 12+ (API 31+):** в `fitstreak_widget_info.xml` добавить:
  - `android:targetCellWidth="4"`, `android:targetCellHeight="2"` (или сделать отдельный 2×2 виджет / `targetCellWidth="2"`, `targetCellHeight="2"` + responsive layouts);
  - `android:minWidth="110dp"`, `android:minHeight="110dp"` (fallback для Android ≤ 11);
  - `android:minResizeWidth="110dp"`, `android:minResizeHeight="110dp"`, `android:maxResizeWidth="530dp"`, `android:maxResizeHeight="250dp"`;
  - `android:previewLayout="@layout/widget_preview"` (масштабируемое, theme-aware превью вместо пустого `widget_layout`);
  - `android:description="@string/widget_description"`;
  - `android:updatePeriodMillis="0"` (управление через наш планировщик).
- **Android 12+ responsive layouts:** передавать `RemoteViews(mapOf(SizeF(110f, 110f) to compactViews, SizeF(250f, 110f) to wideViews))`, либо проверять `appWidgetManager.getAppWidgetOptions(widgetId)` (`OPTION_APPWIDGET_MIN_WIDTH`) для старых API — тогда пользователь получит красивый компактный 2×2 (огонь + число стрика + «Старт/Готово») и полный 4×2 (стрик, XP, 7-дневная полоска, вечерний CTA).
- **Android 15+ (API 35+):** можно пушить живое превью в галерею виджетов через `AppWidgetManager.setWidgetPreview(...)` (лимит ~2 раза/час на провайдер; `home_widget-0.10.0` поддерживает `HomeWidget.updateWidgetPreview` только для Glance-виджетов — для Views-виджета вызов делается напрямую в Kotlin). Подробности в [Advanced App Widgets](https://developer.android.com/develop/ui/views/appwidgets/advanced).

---

## Конкретные архитектурные рекомендации для FitStreak v2.0

### A. Виджет рабочего стола (высокий приоритет)

1. **Перейти с PNG-скриншота на нативный XML `RemoteViews`** (2 макета: компактный `2×2` и широкий `4×2`, с ресурсами `values/` и `values-night/` для автоматической светлой/тёмной темы).
2. **Контракт данных (`SharedPreferences` через `HomeWidget.saveWidgetData`):**
   - Сохранять одну компактную JSON-строку `widget_state_v2`:
     - `streakCount`, `weeklyXp`, `isWeeklyStreak`, `workoutsDone`, `workoutsTarget`;
     - `lastCompletionDate` (`yyyy-MM-dd` в локальном календаре);
     - `completedWeekDates` (список `yyyy-MM-dd` выполненных тренировок за последние 14 дней — чтобы смена недели в понедельник в полночь работала без запуска Flutter!);
     - `workoutTypeLabel`, `locale` (`ru`/`en`), `ctaHourEvening` (по умолчанию `19`).
   - В `FitStreakWidget.kt` при **каждом** `onUpdate` вычислять по текущему `LocalDate` / `Calendar`: `doneToday`, `todayIdx` (Пн=0…Вс=6), `isEveningUrgent = !ctaDone && hour >= 19`, актуальный текст кнопки (`Старт` / `Спасти · 2м` / `Готово`).
   - Если `widget_state_v2` ещё отсутствует (пользователь добавил виджет до первого запуска) — показывать дружелюбное нативное состояние («Открой FitStreak, чтобы начать стрик» + кнопка «Открыть»).
   - **Полностью убрать `renderFlutterWidget(logicalSize: Size(800, 400))`** — исчезает риск 11.5 МБ bitmap и проблема зависшего «вчерашнего» PNG.
3. **Надёжное расписание без `SCHEDULE_EXACT_ALARM`:**
   - В `fitstreak_widget_info.xml`: `android:updatePeriodMillis="0"`.
   - Поставить будильники `AlarmManager.setAndAllowWhileIdle(RTC_WAKEUP, ...)` на **ближайшие 2 ключевых момента**: ближайшие `19:00` локально и ближайшие `00:01` локально (можно через готовый `HomeWidget.scheduleWidgetUpdates` или свой `WidgetUpdateScheduler.kt` — второй предпочтительнее, потому что сразу умеет пересчитывать wall-clock после смены таймзоны!).
   - Зарегистрировать ресивер на `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `TIME_SET`, `TIMEZONE_CHANGED`, `DATE_CHANGED` — при получении любого события вызывать мгновенный `updateAllWidgets()` (без `FlutterEngine`, <10 мс!) и переставлять следующий будильник на `19:00`/`00:01`.
   - Подстраховка: редкий `PeriodicWorkRequest` (`WorkManager`, раз в 6 часов, без требований сети/зарядки) — дотягивает виджет, если OEM-прошивка (MIUI/HyperOS/EMUI) придушила `AlarmManager`.
   - **Не запрашивать `SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM`**, сохранив соответствие текущему решению в `notification_service_stub.dart`.
4. **Попутные фиксы в Flutter-слое:**
   - Вызывать синхронизацию `widget_state_v2` из одного места (например, `StreakNotifier` / `MainShell` при загрузке и любом изменении стрика, XP, целей, локали, темы), а не только внутри `HomeScreen.build` `ref.listen`.
   - Исправить учёт `ThemeMode.system` (сейчас проверяется `nextMode == ThemeMode.dark`), заменить `debugPrint` на `ErrorReporter.record`, использовать `DateTime.utc(y, m, d)` для разницы календарных дней (DST-безопасно по правилам FitStreak).
   - На `PendingIntent` клика по виджету продолжать использовать явный `MainActivity::class.java` с `fitstreak://home_widget`.

### B. Динамические иконки и адаптивные иконки (низкий риск)

1. **Добавить `<monochrome>` слой** в `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml` (обязательно для красивого Material You на Android 13–16).
2. **Не использовать `<activity-alias>` для автоматической смены иконки по состоянию стрика из фона** — это плохо поддерживается OEM-лаунчерами и несёт риски модерации в Google Play, RuStore, Galaxy Store и AppGallery.
3. Если команда всё же захочет **пользовательский выбор иконки** (награда/тема для Pro в v2.x):
   - Делать строго opt-in в настройках, с честным предупреждением о возможной задержке/пропаже из папок на Samsung/Xiaomi.
   - Не трогать `.MainActivity` для deep links, виджетов и RuStore Pay (`VIEW`-фильтр `fitstreakpay://` и `exported="true"` остаются на `.MainActivity`).
   - В коде переключения: сначала `ENABLED` для нового алиаса, затем `DISABLED` для старого, с `DONT_KILL_APP`, в `try/catch` + `ErrorReporter.record`.
   - **Обязательно спланировать миграцию** существующих установок с `.MainActivity` (`MAIN/LAUNCHER`) до публикации сборки с алиасами, и отключить авто-переключение на Huawei AppGallery.

---

## Источники

### Официальная документация Android Developers (проверены)
- [`<activity-alias>` manifest element](https://developer.android.com/guide/topics/manifest/activity-alias-element)
- [`PackageManager.setComponentEnabledSetting`](https://developer.android.com/reference/android/content/pm/PackageManager#setComponentEnabledSetting(android.content.ComponentName,%20int,%20int))
- [`PackageManager.DONT_KILL_APP`](https://developer.android.com/reference/android/content/pm/PackageManager#DONT_KILL_APP)
- [Adaptive icons & monochrome layer (Views)](https://developer.android.com/develop/ui/views/launch/icon_design_adaptive) и [(Compose / Android 16 notes)](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive)
- [Behavior changes: Android 16 (API 36)](https://developer.android.com/about/versions/16/behavior-changes-16)
- [App Widgets Overview (`updatePeriodMillis`, 30 min floor)](https://developer.android.com/develop/ui/views/appwidgets/overview)
- [Enhance your widget (`targetCellWidth`, `previewLayout`, sizing)](https://developer.android.com/develop/ui/views/appwidgets/enhance)
- [Widget Layouts (responsive `RemoteViews`)](https://developer.android.com/develop/ui/views/appwidgets/layouts)
- [Widget Previews (Android 15 `setWidgetPreview`)](https://developer.android.com/develop/ui/views/appwidgets/previews)
- [Advanced App Widgets](https://developer.android.com/develop/ui/views/appwidgets/advanced)
- [`AppWidgetProviderInfo`](https://developer.android.com/reference/android/appwidget/AppWidgetProviderInfo)
- [`AppWidgetManager.updateAppWidget` & `RemoteViews`](https://developer.android.com/reference/android/appwidget/AppWidgetManager#updateAppWidget(int,%20android.widget.RemoteViews))
- [Managing Bitmap Memory](https://developer.android.com/topic/performance/memory/bitmaps)
- [Schedule alarms (`AlarmManager`)](https://developer.android.com/develop/background-work/services/alarms/schedule) и [`AlarmManager` API reference](https://developer.android.com/reference/android/app/AlarmManager)
- [Schedule exact alarms are denied by default (Android 14 / API 33+)](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms)
- [Optimize for Doze and App Standby](https://developer.android.com/training/monitoring-device-state/doze-standby)
- [Implicit Broadcast Exceptions](https://developer.android.com/develop/background-work/background-tasks/broadcasts/broadcast-exceptions)
- [Define Work (`WorkManager` / `setExpedited`)](https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work) и [`PeriodicWorkRequest`](https://developer.android.com/reference/androidx/work/PeriodicWorkRequest)

### Google Issue Tracker
- [Issue #37070733 — поведение `setComponentEnabledSetting` / `DONT_KILL_APP` при отключении активного компонента](https://issuetracker.google.com/issues/37070733)
- [Issue #279505991 — рассинхронизация иконки в App Info при смене `<activity-alias>`](https://issuetracker.google.com/issues/279505991)

### Политики магазинов приложений
- [Google Play Developer Content Policy](https://play.google/developer-content-policy/) и [Play Console Help — Deceptive Behavior / Misleading Claims](https://support.google.com/googleplay/android-developer/answer/17006354?hl=en)
- [RuStore — Карточка приложения: что проверить перед модерацией (иконка и метаданные)](https://www.rustore.ru/developer/blog/kartochka-prilozheniya-v-rustore-chto-proverit-pered-moderaciej) и [Документация разработчикам](https://www.rustore.ru/help/developers)
- [Samsung Galaxy Store — Self-Check List](https://developer.samsung.com/galaxy-store/self-check-list-galaxy.html)
- [Huawei AppGallery — App Icon Configuration Best Practices](https://developer.huawei.com/consumer/en/doc/best-practices/bpta-app-icon-configuration/)

### Пакет `home_widget` и локальный код
- [`home_widget` на pub.dev](https://pub.dev/packages/home_widget) и [репозиторий `ABausG/home_widget`](https://github.com/ABausG/home_widget)
- Исходный код установленного `home_widget-0.10.0`: `lib/src/home_widget.dart`, `HomeWidgetScheduler.kt`, `HomeWidgetScheduledUpdateReceiver.kt`, `HomeWidgetBackgroundWorker.kt`, `HomeWidgetPlugin.kt`.
- Файлы FitStreak: `android/app/src/main/AndroidManifest.xml`, `android/app/src/rustore/AndroidManifest.xml`, `android/app/build.gradle.kts`, `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`, `android/app/src/main/kotlin/com/fitstreak/app/FitStreakWidget.kt`, `android/app/src/main/res/layout/widget_layout.xml`, `android/app/src/main/res/xml/fitstreak_widget_info.xml`, `lib/widgets/widget_ui.dart`, `lib/screens/home_screen.dart`, `lib/services/notification_service_stub.dart`.
