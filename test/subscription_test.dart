import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/services/subscription_service.dart';

void main() {
  group('SubscriptionState', () {
    test('по умолчанию isPro=false, copyWith обновляет поля', () {
      const s = SubscriptionState();
      expect(s.isPro, isFalse);
      expect(s.isLoading, isFalse);

      final pro = s.copyWith(isPro: true, isConfigured: true);
      expect(pro.isPro, isTrue);
      expect(pro.isConfigured, isTrue);
    });
  });

  group('PaywallScreen', () {
    testWidgets('показывает планы и переключает текст кнопки с годового на месячный',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PaywallScreen(primaryColor: Colors.orange),
          ),
        ),
      );

      expect(find.text('FitStreak Pro'), findsOneWidget);
      expect(find.text('Попробовать 7 дней бесплатно'), findsOneWidget);

      await tester.tap(find.text('Месячный план'));
      await tester.pump();

      expect(find.text('Оформить FitStreak Pro'), findsOneWidget);
    });
  });
}
