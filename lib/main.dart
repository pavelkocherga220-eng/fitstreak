import 'package:flutter/foundation.dart'
    show PlatformDispatcher, kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'l10n/app_strings.dart';
import 'models/app_theme.dart';
import 'models/user_profile.dart';
import 'providers/streak_provider.dart';
import 'screens/disclaimer_screen.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/notification_service.dart';
import 'services/remote_config_service.dart';
import 'services/storage_service.dart';
import 'services/subscription_service.dart';
import 'sound/sound_player.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
      await FirebaseAppCheck.instance.activate(
        androidProvider: kDebugMode
            ? AndroidProvider.debug
            : AndroidProvider.playIntegrity,
      );
      await RemoteConfigService.init();
    } catch (e) {
      debugPrint('Firebase init failed: $e');
    }
    try {
      await initNotifications();
    } catch (e) {
      debugPrint('Notifications init failed: $e');
    }
    preloadSounds();
  }

  runApp(const ProviderScope(child: FitStreakApp()));
}

class FitStreakApp extends ConsumerStatefulWidget {
  const FitStreakApp({super.key});

  @override
  ConsumerState<FitStreakApp> createState() => _FitStreakAppState();
}

class _FitStreakAppState extends ConsumerState<FitStreakApp> {
  static const String _themeKey = 'theme_index';
  static const String _disclaimerKey = 'disclaimer_accepted';
  static const String _onboardingKey = 'onboarding_completed';

  int _selectedThemeIndex = 0;
  bool _disclaimerAccepted = false;
  bool _onboardingCompleted = false;
  bool _autoStartIntro = false;
  bool _prefsLoaded = false;

  final List<AppThemeData> _themes = const [
    AppThemeData(
      name: 'Классический огонь 🔥',
      primary: Colors.orange,
      secondary: Colors.deepOrange,
      background: Color(0xFF121212),
    ),
    AppThemeData(
      name: 'Неоновый киберпанк ⚡',
      primary: Colors.purpleAccent,
      secondary: Colors.cyanAccent,
      background: Color(0xFF0F0C1B),
    ),
    AppThemeData(
      name: 'Лесная свежесть 🌿',
      primary: Colors.teal,
      secondary: Colors.green,
      background: Color(0xFF0A140E),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadAppPrefs();
    Future.microtask(() => ref.read(subscriptionProvider.notifier).init());
  }

  Future<void> _loadAppPrefs() async {
    try {
      final box = await StorageService.open();
      if (!mounted) return;
      final savedTheme = (box.get(_themeKey) as int?) ?? 0;
      final accepted = (box.get(_disclaimerKey) as bool?) ?? false;
      final onboarded = (box.get(_onboardingKey) as bool?) ?? false;
      setState(() {
        _selectedThemeIndex = savedTheme.clamp(0, _themes.length - 1);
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
    await ref.read(streakProvider.notifier).completeOnboarding(
          profile: profile,
          reminderTime: reminderTime,
        );
    try {
      await scheduleReminders([reminderTime]);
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

  Future<void> _changeTheme(int index) async {
    final clamped = index.clamp(0, _themes.length - 1);
    setState(() => _selectedThemeIndex = clamped);
    try {
      final box = await StorageService.open();
      await box.put(_themeKey, clamped);
    } catch (e) {
      debugPrint('theme save error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = _themes[_selectedThemeIndex];

    Widget home;
    if (!_prefsLoaded) {
      home = const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    } else if (!_disclaimerAccepted) {
      home = DisclaimerScreen(
        primaryColor: currentTheme.primary,
        onAccepted: _acceptDisclaimer,
      );
    } else if (!_onboardingCompleted) {
      home = OnboardingScreen(
        primaryColor: currentTheme.primary,
        onCompleted: _completeOnboarding,
      );
    } else {
      home = MainShell(
        currentTheme: currentTheme,
        themes: _themes,
        selectedThemeIndex: _selectedThemeIndex,
        onThemeChanged: _changeTheme,
        autoStartIntroWorkout: _autoStartIntro,
      );
    }

    final appLocale = ref.watch(localeProvider);

    return MaterialApp(
      title: 'FitStreak',
      debugShowCheckedModeBanner: false,
      locale: appLocale,
      supportedLocales: const [
        Locale('ru'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: currentTheme.background,
        primaryColor: currentTheme.primary,
        useMaterial3: true,
      ),
      home: home,
    );
  }
}
