import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'error_reporter.dart';
import 'storage_service.dart';

/// Запрос оценки приложения с маршрутизацией по Стор-флавору:
/// - `rustore` / `appGallery`: мягкий диалог после 3-й тренировки + deep-link стора.
/// - `googlePlay`: системный `in_app_review`.
class ReviewService {
  static const String _requestedKey = 'in_app_review_requested';
  static const String _pendingSoftKey = 'review_soft_prompt_pending';
  static const int triggerWorkoutCount = 3;

  @visibleForTesting
  static Future<Box<dynamic>> Function()? openPrefsBoxOverride;

  static Future<Box<dynamic>> _openPrefs() =>
      (openPrefsBoxOverride ?? StorageService.openPrefsBox)();

  static const String _packageId = 'com.fitstreak.app';
  static final Uri _ruStoreDeepLink =
      Uri.parse('rustore://apps.rustore.ru/app/$_packageId');
  static final Uri _ruStoreWebUrl =
      Uri.parse('https://www.rustore.ru/catalog/app/$_packageId');
  static final Uri _appGallerySearchUrl =
      Uri.parse('https://appgallery.huawei.com/search/FitStreak');
  static final Uri _googlePlayUrl =
      Uri.parse('https://play.google.com/store/apps/details?id=$_packageId');

  static bool shouldRequestReview({
    required int totalWorkouts,
    required bool alreadyRequested,
  }) {
    return !alreadyRequested && totalWorkouts >= triggerWorkoutCount;
  }

  /// Возвращает true для сторов, где вместо системного in-app review используется
  /// мягкий встроенный диалог с переходом в магазин.
  static bool usesSoftDialog(StoreConfig storeConfig) =>
      storeConfig.isRuStore || storeConfig.isAppGallery;

  /// Список URI для открытия страницы оценки (сначала deep-link, затем web fallback).
  static List<Uri> storeReviewUris(StoreConfig storeConfig) {
    if (storeConfig.isRuStore) {
      return [_ruStoreDeepLink, _ruStoreWebUrl];
    }
    if (storeConfig.isAppGallery) {
      final appId = storeConfig.appGalleryAppId.trim();
      if (appId.isNotEmpty) {
        return [
          Uri.parse('appmarket://details?id=$appId'),
          Uri.parse('https://appgallery.huawei.com/app/$appId'),
        ];
      }
      return [
        Uri.parse('appmarket://details?id=$_packageId'),
        _appGallerySearchUrl,
      ];
    }
    return [_googlePlayUrl];
  }

  static Future<bool> _defaultLaunch(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  static Future<void> maybeRequestReview(
    int totalWorkouts, {
    StoreConfig? storeConfig,
    Future<bool> Function()? isInAppReviewAvailable,
    Future<void> Function()? requestInAppReview,
  }) async {
    if (kIsWeb || totalWorkouts < triggerWorkoutCount) return;
    try {
      final config = storeConfig ?? StoreConfig.fromEnvironment();
      final box = await _openPrefs();
      final alreadyRequested = (box.get(_requestedKey) as bool?) ?? false;
      if (!shouldRequestReview(
        totalWorkouts: totalWorkouts,
        alreadyRequested: alreadyRequested,
      )) {
        return;
      }

      if (usesSoftDialog(config)) {
        await box.put(_pendingSoftKey, true);
        return;
      }

      final available = isInAppReviewAvailable != null
          ? await isInAppReviewAvailable()
          : await InAppReview.instance.isAvailable();
      if (available) {
        if (requestInAppReview != null) {
          await requestInAppReview();
        } else {
          await InAppReview.instance.requestReview();
        }
        await box.put(_requestedKey, true);
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'ReviewService.maybeRequestReview',
      );
    }
  }

  /// Открывает страницу оценки в текущем сторе (ручная кнопка в профиле или из диалога).
  static Future<bool> openManualReview({
    required StoreConfig storeConfig,
    Future<bool> Function(Uri uri)? launcher,
    Future<void> Function()? openGooglePlayListing,
  }) async {
    if (storeConfig.isGooglePlay) {
      try {
        if (openGooglePlayListing != null) {
          await openGooglePlayListing();
        } else {
          await InAppReview.instance.openStoreListing();
        }
        return true;
      } catch (e, stack) {
        ErrorReporter.record(
          e,
          stack,
          reason: 'ReviewService.openManualReview.googlePlay',
        );
      }
    }

    final launch = launcher ?? _defaultLaunch;
    for (final uri in storeReviewUris(storeConfig)) {
      try {
        final ok = await launch(uri);
        if (ok) return true;
      } catch (e, stack) {
        ErrorReporter.record(
          e,
          stack,
          reason: 'ReviewService.openManualReview.launch',
        );
      }
    }
    return false;
  }

  /// Показывает отложенный мягкий диалог оценки для RuStore / AppGallery после
  /// возвращения с 3-й тренировки (ровно один раз).
  static Future<void> maybeShowPendingSoftReview(
    BuildContext context, {
    required StoreConfig storeConfig,
    Future<bool> Function(Uri uri)? launcher,
  }) async {
    if (!usesSoftDialog(storeConfig) || !context.mounted) return;
    try {
      final box = await _openPrefs();
      final pending = (box.get(_pendingSoftKey) as bool?) ?? false;
      final alreadyRequested = (box.get(_requestedKey) as bool?) ?? false;
      if (!pending || alreadyRequested) return;

      await box.put(_pendingSoftKey, false);
      await box.put(_requestedKey, true);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'ReviewService.maybeShowPendingSoftReview',
      );
      return;
    }

    if (!context.mounted) return;
    final s = AppStrings.of(context);
    final c = context.appColors;
    final shouldRate = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
        ),
        icon: Icon(
          Icons.star_rounded,
          size: 40,
          color: c.primary,
        ),
        title: Text(
          s.t('Нравится FitStreak?', 'Enjoying FitStreak?'),
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800),
        ),
        content: Text(
          s.t(
            'Вы уже завершили 3 тренировки! Короткий отзыв в ${storeConfig.storeName} поможет другим найти приложение.',
            'You have completed 3 workouts! A quick review on ${storeConfig.storeName} helps others discover the app.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(
              s.t('Позже', 'Later'),
              style: TextStyle(color: c.textSecondary),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.primary),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(s.t('Оценить', 'Rate')),
          ),
        ],
      ),
    );

    if (shouldRate == true && context.mounted) {
      final ok = await openManualReview(
        storeConfig: storeConfig,
        launcher: launcher,
      );
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t('Не удалось открыть ссылку', 'Could not open link'),
            ),
          ),
        );
      }
    }
  }
}
