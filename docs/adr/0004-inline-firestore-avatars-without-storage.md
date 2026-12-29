# Inline-хранение «Фото профиля» в Firestore без Firebase Storage

В FitStreak v2.0 мы кодируем пользовательское **Фото профиля** в `128×128 WebP` (lossy, качество `75` с авто-шагом до `45` и fallback на `JPEG`, жёсткий лимит **≤20 КБ** байт / **≤27 КБ** base64, авто-сброс EXIF/GPS) и храним его inline прямо в `users/{uid}` и `leaderboard/{uid}` (поля `avatar_b64`, `avatar_mime`, `avatar_updated_at`) без Firebase Storage и без отдельной коллекции `avatars/{uid}`. На клиенте байты своего фото вынесены в отдельное локальное хранилище (вне `fitstreak_data_backup` и `exportJson()`), а выбор, кроп и сжатие работают через `image_picker` (системный Android Photo Picker и `ACTION_IMAGE_CAPTURE` без разрешений `READ_MEDIA_IMAGES`/`CAMERA`), собственный Flutter-экран кропа 1:1 и `flutter_image_compress` (без `UCropActivity`). Такое решение вписывается в бесплатный Firebase Spark без изменения `firestore.rules`, удерживает открытие **Гибридной лиги** в рамках одного запроса (вместо +30 чтений) и минимизирует APK и риски модерации сторов (RuStore, AppGallery, Google Play).

## Considered Options

- **Firebase Storage / внешний CDN:** недоступно на текущем тарифе Spark без привязки биллинга и усложняет удаление/приватность (152-ФЗ) и non-GMS релиз.
- **Отдельная коллекция `avatars/{uid}` в Firestore:** облегчает документы `leaderboard/{uid}`, но добавляет до 30 лишних чтений при каждом открытии вкладки «Лига», быстро расходуя дневную квоту Spark.
- **Хранить `avatar_b64` внутри `StreakState` / `fitstreak_data`:** дублирует ~20–27 КБ в `fitstreak_data_backup` при каждом сохранении тренировки и раздувает JSON-экспорт.
- **Прямой `NetworkImage(user.photoURL!)` из Google-аккаунта:** зависит от внешних CDN Google (проблемы на non-GMS и в оффлайне) и не унифицируется с **Гибридной лигой**; заменено ручным импортом `photoURL` только в `googlePlay` через единый пайплайн кропа/сжатия.
- **Нативный `image_cropper` (`UCropActivity`):** добавляет лишнюю Activity в `AndroidManifest.xml`, требует отдельной темизации под тёмную/светлую тему и увеличивает APK на ~1–2 МБ.
- **Ограничить показ фото локальным режимом или запретить гостям:** снижает живость **Гибридной лиги** и ломает нулевой барьер входа **Гостевого профиля**; заменено клиентской валидацией + локальным «Скрыть фото» и жалобой по `mailto:` (с резервным гейтом на этапе Blaze).

## Consequences

- В режиме Spark клиент пишет `avatar_b64`, `avatar_mime`, `avatar_updated_at` в `users/{uid}` и `leaderboard/{uid}`; при сбросе на пресет отправляется `FieldValue.delete()` для `avatar_b64`/`avatar_mime` при сохранении нового `avatar_updated_at` (tombstone), чтобы старое устройство не воскресило удалённое фото.
- При переходе на Blaze (`ENABLE_CLOUD_FUNCTIONS=true`) `functions/src/index.ts` должен переносить не только `avatar_index`, но и `avatar_b64`, `avatar_mime`, `avatar_updated_at` в `leaderboard/{uid}` (обновление фото пойдёт через callable или trigger).
- Для безопасного отображения чужих строк в **Гибридной лиге** клиент обязан валидировать размер base64 (≤27 КБ) и magic bytes (`JPEG`/`PNG`/`WebP`), декодировать через LRU-кэш (`uid + avatar_updated_at`) и падать на пресет/инициалы при любой ошибке.
- В `AndroidManifest.xml` не добавляются `READ_MEDIA_IMAGES` и `CAMERA`, а в `res/xml/file_paths.xml` нужно открыть `<cache-path>` для временных файлов камеры.
- В `Terms of Use` и `Privacy Policy` фиксируются правила UGC для публичной лиги, удаление EXIF/GPS и удаление фото при удалении аккаунта.
