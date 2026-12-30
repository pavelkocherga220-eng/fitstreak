import 'dart:async';

import 'package:flutter/foundation.dart'
    show PlatformDispatcher, kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'config/legal_config.dart';
import 'config/store_config.dart';
import 'l10n/app_strings.dart';
import 'models/app_theme.dart';
import 'models/user_profile.dart';
import 'providers/auth_provider.dart';
import 'providers/streak_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/app_check_service.dart';
import 'services/error_reporter.dart';
import 'services/notification_service.dart';
import 'services/pro_cache_service.dart';
import 'services/remote_config_service.dart';
import 'services/secure_key_store.dart';
import 'services/storage_service.dart';
import 'services/subscription_service.dart';
import 'services/voice_service.dart';
import 'theme/app_theme.dart';
import 'widgets/exercise_visual.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(LegalConfig.loadAppVersion());

  // Вместо пустого серого экрана в release показываем аккуратную карточку ошибки
  ErrorWidget.builder = (FlutterErrorDetails details) {
    final s = AppStrings.forCode(PlatformDispatcher.instance.locale.languageCode);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: AppColors.darkBg,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.darkSurface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.darkBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.primary,
                    size: 36,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.t('Что-то пошло не так', 'Something went wrong'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.darkTextPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    kDebugMode
                        ? details.exceptionAsString()
                        : s.t(
                            'Попробуйте вернуться назад или перезапустить экран.',
                            'Try going back or reopening this screen.',
                          ),
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.darkTextSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  };
  await Hive.initFlutter();
  final storeConfig = StoreConfig.fromEnvironment();
  const keyStore = FlutterSecureKeyStore();
  final proCache = ProCacheService(keyStore: keyStore);
  try {
    await StorageService.init(
      onMigrateLegacyPro: (ownerUid, isPro) => proCache.write(
        isPro: isPro,
        uid: ownerUid,
        storeChannel: storeConfig.channel,
      ),
    );
  } catch (e, stack) {
    ErrorReporter.record(e, stack, reason: 'main.storageInit');
  }

  if (!kIsWeb) {
    try {
      await Firebase.initializeApp();
      FlutterError.onError =
          FirebaseCrashlytics.instance.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
      unawaited(
        activateAppCheckIfSupported(
          storeConfig: storeConfig,
          activate: () => FirebaseAppCheck.instance.activate(
            androidProvider: kDebugMode
                ? AndroidProvider.debug
                : AndroidProvider.playIntegrity,
          ),
        ).catchError((Object e, StackTrace stack) {
          ErrorReporter.record(e, stack, reason: 'main.appCheckInit');
        }),
      );
      unawaited(
        RemoteConfigService.init().catchError((Object e, StackTrace stack) {
          ErrorReporter.record(e, stack, reason: 'main.remoteConfigInit');
        }),
      );
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'main.firebaseInit');
    }
    unawaited(
      initNotifications(requestPermission: false).catchError(
        (Object e, StackTrace stack) {
          ErrorReporter.record(e, stack, reason: 'main.notificationsInit');
        },
      ),
    );
  }

  final initialUid = (!kIsWeb && Firebase.apps.isNotEmpty)
      ? FirebaseAuth.instance.currentUser?.uid
      : null;
  final preloadedIsPro = await proCache.preload(
    uid: initialUid,
    storeChannel: storeConfig.channel,
  );
  bool? initialOnboardingCompleted;
  if (Hive.isBoxOpen(StorageService.prefsBoxName)) {
    initialOnboardingCompleted =
        (Hive.box<dynamic>(StorageService.prefsBoxName)
                .get('onboarding_completed') as bool?) ??
        false;
  }

  ExerciseVisual.preloadManifest();
  runApp(
    ProviderScope(
      overrides: [
        secureKeyStoreProvider.overrideWithValue(keyStore),
        proCacheServiceProvider.overrideWithValue(proCache),
        preloadedProStatusProvider.overrideWithValue(preloadedIsPro),
      ],
      child: FitStreakApp(
        initialOnboardingCompleted: initialOnboardingCompleted,
      ),
    ),
  );
}

class FitStreakApp extends ConsumerStatefulWidget {
  final bool? initialOnboardingCompleted;

  const FitStreakApp({super.key, this.initialOnboardingCompleted});

  @override
  ConsumerState<FitStreakApp> createState() => _FitStreakAppState();
}

class _FitStreakAppState extends ConsumerState<FitStreakApp> {
  static const String _onboardingKey = 'onboarding_completed';

  bool _onboardingCompleted = false;
  bool _autoStartIntro = false;
  bool _prefsLoaded = false;
  StreamSubscription<User?>? _authSub;

  // Обратная совместимость для экранов, которые переводятся на AppTheme пошагово.
  static const List<AppThemeData> _legacyThemes = [
    AppThemeData(
      name: 'Dark',
      primary: AppColors.primary,
      secondary: AppColors.success,
      background: AppColors.darkBg,
    ),
    AppThemeData(
      name: 'Light',
      primary: AppColors.primary,
      secondary: AppColors.success,
      background: AppColors.lightBg,
    ),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialOnboardingCompleted != null) {
      _onboardingCompleted = widget.initialOnboardingCompleted!;
      _prefsLoaded = true;
    } else {
      _loadAppPrefs();
    }
    final initialLocale = ref.read(localeProvider);
    VoiceService.instance.setLanguageCode(
      initialLocale?.languageCode ??
          PlatformDispatcher.instance.locale.languageCode,
    );
    Future.microtask(() async {
      final subNotifier = ref.read(subscriptionProvider.notifier);
      await subNotifier.init();
      if (!kIsWeb && Firebase.apps.isNotEmpty) {
        final guest = await ref.read(authServiceProvider).ensureGuestProfile();
        await subNotifier.syncUser(
          guest?.uid ?? FirebaseAuth.instance.currentUser?.uid,
        );
      }
    });
    if (!kIsWeb && Firebase.apps.isNotEmpty) {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        unawaited(
          ref.read(subscriptionProvider.notifier).syncUser(user?.uid),
        );
      });
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _loadAppPrefs() async {
    try {
      final box = await StorageService.openPrefsBox();
      if (!mounted) return;
      final onboarded = (box.get(_onboardingKey) as bool?) ?? false;
      setState(() {
        _onboardingCompleted = onboarded;
        _prefsLoaded = true;
      });
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'FitStreakApp._loadAppPrefs');
      if (mounted) setState(() => _prefsLoaded = true);
    }
  }

  Future<void> _completeOnboarding({
    required UserProfile profile,
    required TimeOfDay reminderTime,
    required bool startIntroWorkout,
  }) async {
    await ref
        .read(streakProvider.notifier)
        .completeOnboarding(profile: profile, reminderTime: reminderTime);
    try {
      if (!kIsWeb) {
        await requestNotificationPermission();
      }
      final isEn = (ref.read(localeProvider)?.languageCode ??
              PlatformDispatcher.instance.locale.languageCode) ==
          'en';
      await scheduleReminders(
        [reminderTime],
        isEn: isEn,
        streakCount: 0,
        enableEveningRescue: true,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FitStreakApp._completeOnboarding.scheduleReminders',
      );
    }
    try {
      final box = await StorageService.openPrefsBox();
      await box.put(_onboardingKey, true);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FitStreakApp._completeOnboarding.savePref',
      );
    }
    if (!mounted) return;
    setState(() {
      _autoStartIntro = startIntroWorkout;
      _onboardingCompleted = true;
    });
  }

  void _onThemeIndexChanged(int index) {
    final mode = index == 1 ? ThemeMode.light : ThemeMode.dark;
    ref.read(themeModeProvider.notifier).setThemeMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final appLocale = ref.watch(localeProvider);
    ref.listen<Locale?>(localeProvider, (_, next) {
      final activeLang =
          next?.languageCode ?? PlatformDispatcher.instance.locale.languageCode;
      VoiceService.instance.setLanguageCode(activeLang);
    });
    ref.listen<int>(onboardingResetSignalProvider, (_, _) {
      if (!mounted) return;
      setState(() {
        _onboardingCompleted = false;
        _autoStartIntro = false;
      });
    });
    final themeMode = ref.watch(themeModeProvider);
    final selectedIndex = themeMode == ThemeMode.light ? 1 : 0;
    final currentTheme = _legacyThemes[selectedIndex];

    Widget home;
    if (!_prefsLoaded) {
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (!_onboardingCompleted) {
      home = OnboardingScreen(
        primaryColor: AppColors.primary,
        onCompleted: _completeOnboarding,
      );
    } else {
      home = MainShell(
        currentTheme: currentTheme,
        themes: _legacyThemes,
        selectedThemeIndex: selectedIndex,
        onThemeChanged: _onThemeIndexChanged,
        autoStartIntroWorkout: _autoStartIntro,
      );
    }

    return MaterialApp(
      title: 'FitStreak',
      debugShowCheckedModeBanner: false,
      locale: appLocale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: home,
    );
  }
}
