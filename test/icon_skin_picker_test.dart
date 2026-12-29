import 'dart:async';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/icon_skin_service.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/icon_skin_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _StubStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;
}

Widget _buildProfileTestApp({
  required StoreConfig storeConfig,
  required StreakState streakState,
  bool isPro = false,
  ThemeData? theme,
  Locale locale = const Locale('ru'),
  Widget? home,
}) {
  return ProviderScope(
    overrides: [
      storeConfigProvider.overrideWithValue(storeConfig),
      preloadedProStatusProvider.overrideWithValue(isPro),
      streakProvider.overrideWith(() => _StubStreakNotifier(streakState)),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: theme ?? AppTheme.dark(),
      home: home ??
          ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: () {},
            onImport: () {},
            onTheme: () {},
          ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(IconSkinService.channelName);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('ProfileScreen Icon Skin visibility by StoreConfig', () {
    testWidgets('hides icon skin row in appGallery flavor', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _buildProfileTestApp(
          storeConfig: const StoreConfig(
            channel: 'appgallery',
            billingEnabled: false,
          ),
          streakState: const StreakState(streakCount: 10),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Виджет на рабочий стол'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Скин иконки'), findsNothing);
    });

    testWidgets('shows icon skin row in rustore flavor and opens picker sheet',
        (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getActiveSkin') return 'classic';
        return call.arguments?['skinId'];
      });

      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _buildProfileTestApp(
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          streakState: const StreakState(streakCount: 10),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Скин иконки'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Скин иконки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Скин иконки'));
      await tester.pumpAndSettle();

      expect(find.text('Классический'), findsOneWidget);
      expect(find.text('Тёмный атлет'), findsOneWidget);
      expect(find.text('Огненный стрик'), findsOneWidget);
      expect(find.text('Золотой чемпион'), findsOneWidget);
      // With BILLING_ENABLED=false, Gold Champion must be unlocked (no PRO lock chip).
      expect(find.text('PRO'), findsNothing);
    });
  });

  group('IconSkinPickerSheet confirmation, guards, locks and errors', () {
    testWidgets('cancel on confirmation dialog does not invoke setActiveSkin; confirm invokes it',
        (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'getActiveSkin') return 'classic';
        if (call.method == 'setActiveSkin') return call.arguments['skinId'];
        return null;
      });

      await tester.pumpWidget(
        _buildProfileTestApp(
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          streakState: const StreakState(streakCount: 2),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showIconSkinPickerSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Tap Dark Athlete -> confirmation dialog appears.
      await tester.tap(find.text('Тёмный атлет'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Обновление иконки'), findsOneWidget);

      // Cancel must NOT switch.
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'setActiveSkin'), isEmpty);

      // Tap again and confirm.
      await tester.tap(find.text('Тёмный атлет'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();

      final setCalls = calls.where((c) => c.method == 'setActiveSkin').toList();
      expect(setCalls.length, 1);
      expect(setCalls.first.arguments, {'skinId': 'dark_athlete'});
    });

    testWidgets('blocks duplicate taps while native setActiveSkin is in flight',
        (tester) async {
      final completer = Completer<String>();
      final setCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getActiveSkin') return 'classic';
        if (call.method == 'setActiveSkin') {
          setCalls.add(call);
          return completer.future;
        }
        return null;
      });

      await tester.pumpWidget(
        _buildProfileTestApp(
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          streakState: const StreakState(streakCount: 10),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showIconSkinPickerSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Тёмный атлет'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Применить'));
      // Advance past the dialog dismiss animation while the native call stays pending.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Native call is still pending; tapping another skin must be ignored.
      await tester.tap(find.text('Огненный стрик'), warnIfMissed: false);
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(setCalls.length, 1);

      completer.complete('dark_athlete');
      await tester.pumpAndSettle();
    });

    testWidgets('shows SnackBar on PlatformException without changing active skin',
        (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getActiveSkin') return 'classic';
        if (call.method == 'setActiveSkin') {
          throw PlatformException(code: 'switch_failed', message: 'Boom');
        }
        return null;
      });

      await tester.pumpWidget(
        _buildProfileTestApp(
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          streakState: const StreakState(streakCount: 10),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showIconSkinPickerSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Золотой чемпион'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Не удалось обновить иконку. Попробуйте ещё раз.'), findsOneWidget);
    });

    testWidgets('locked fireStreak shows X/7 progress and does not open confirmation dialog',
        (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'getActiveSkin') return 'classic';
        return null;
      });

      await tester.pumpWidget(
        _buildProfileTestApp(
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          streakState: const StreakState(streakCount: 3),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showIconSkinPickerSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('3/7 дн.'), findsOneWidget);
      await tester.tap(find.text('Огненный стрик'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(calls.where((c) => c.method == 'setActiveSkin'), isEmpty);
      expect(find.textContaining('3/7 дн.'), findsWidgets);
    });

    testWidgets('locked goldChampion opens PaywallTrigger.proPersonalization when BILLING_ENABLED=true',
        (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getActiveSkin') return 'classic';
        return null;
      });

      await tester.pumpWidget(
        _buildProfileTestApp(
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: true,
          ),
          isPro: false,
          streakState: const StreakState(streakCount: 10),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showIconSkinPickerSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('PRO'), findsOneWidget);
      await tester.tap(find.text('Золотой чемпион'));
      await tester.pumpAndSettle();

      final paywall = tester.widget<PaywallScreen>(find.byType(PaywallScreen));
      expect(paywall.trigger, PaywallTrigger.proPersonalization);
    });

    testWidgets('renders cleanly at 360x800 with 1.3x text scale in Dark and Light themes',
        (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getActiveSkin') return 'classic';
        return null;
      });

      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final theme in [AppTheme.dark(), AppTheme.light()]) {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.3),
            ),
            child: _buildProfileTestApp(
              theme: theme,
              storeConfig: const StoreConfig(
                channel: 'rustore',
                billingEnabled: true,
              ),
              isPro: false,
              streakState: const StreakState(streakCount: 3),
              home: const Scaffold(
                body: IconSkinPickerSheet(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
