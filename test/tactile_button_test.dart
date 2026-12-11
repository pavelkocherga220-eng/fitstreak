import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/tactile_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Tactile3DButton срабатывает по тапу и блокируется при onPressed=null', (
    tester,
  ) async {
    var taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Column(
            children: [
              Tactile3DButton(
                onPressed: () => taps++,
                color: AppColors.primary,
                icon: Icons.play_arrow_rounded,
                label: 'Старт',
              ),
              const Tactile3DButton(
                onPressed: null,
                color: AppColors.primary,
                label: 'Недоступно',
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Старт'));
    await tester.pumpAndSettle();
    expect(taps, 1);

    await tester.tap(find.text('Недоступно'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });
}