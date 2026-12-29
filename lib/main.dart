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
import 'providers/streak_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/disclaimer_screen.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/app_check_service.dart';
import 'services/notification_service.dart';
import 'services/remote_config_service.dart';
import 'services/storage_service.dart';
import 'services/subscription_service.dart';
import 'services/voice_service.dart';
import 'sound/sound_player.dart';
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
  try {
    await StorageService.open();
  } catch (e) {
    debugPrint('Hive open failed: $e');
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
      await activateAppCheckIfSupported(
        storeConfig: StoreConfig.fromEnvironment(),
        activate: () => FirebaseAppCheck.instance.activate(
          androidProvider: kDebugMode
              ? AndroidProvider.debug
              : AndroidProvider.playIntegrity,
        ),
      );
      await RemoteConfigService.init();
    } catch (e) {
      debugPrint('Firebase init failed: $e');
    }
    try {
      await initNotifications(requestPermission: false);
    } catch (e) {
      debugPrint('Notifications init failed: $e');
    }
    preloadSounds();
  }

  ExerciseVisual.preloadManifest();
  runApp(const ProviderScope(child: FitStreakApp()));
}

class FitStreakApp extends ConsumerStatefulWidget {
  const FitStreakApp({super.key});

  @override
  ConsumerState<FitStreakApp> createState() => _FitStreakAppState();
}

class _FitStreakAppState extends ConsumerState<FitStreakApp> {
  static const String _disclaimerKey = 'disclaimer_accepted';
  static const String _onboardingKey = 'onboarding_completed';

  bool _disclaimerAccepted = false;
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
    _loadAppPrefs();
    final initialLocale = ref.read(localeProvider);
    VoiceService.instance.setLanguageCode(
      initialLocale?.languageCode ??
          PlatformDispatcher.instance.locale.languageCode,
    );
    Future.microtask(() async {
      final subNotifier = ref.read(subscriptionProvider.notifier);
      await subNotifier.init();
      if (!kIsWeb && Firebase.apps.isNotEmpty) {
        await subNotifier.syncUser(FirebaseAuth.instance.currentUser?.uid);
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
      final box = await StorageService.open();
      if (!mounted) return;
      final accepted = (box.get(_disclaimerKey) as bool?) ?? false;
      final onboarded = (box.get(_onboardingKey) as bool?) ?? false;
      setState(() {
        _disclaimerAccepted = accepted;
        _onboardingCompleted = onboarded;
        _prefsLoaded = true;
      });
    } catch (e) {
      debugPrint('app prefs load error: $e');
      if (mounted) setState(() => _prefsLoaded = true);
    }
  }

  Future<void> _acceptDisclaimer() async {
    setState(() => _disclaimerAccepted = true);
    try {
      final box = await StorageService.open();
      await box.put(_disclaimerKey, true);
    } catch (e) {
      debugPrint('disclaimer save error: $e');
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
    } catch (e) {
      debugPrint('scheduleReminders onboarding error: $e');
    }
    try {
      final box = await StorageService.open();
      await box.put(_onboardingKey, true);
    } catch (e) {
      debugPrint('onboarding save error: $e');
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
    final themeMode = ref.watch(themeModeProvider);
    final selectedIndex = themeMode == ThemeMode.light ? 1 : 0;
    final currentTheme = _legacyThemes[selectedIndex];

    Widget home;
    if (!_prefsLoaded) {
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (!_disclaimerAccepted) {
      home = DisclaimerScreen(
        primaryColor: AppColors.primary,
        onAccepted: _acceptDisclaimer,
      );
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
