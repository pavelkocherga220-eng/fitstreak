import 'package:fitstreak/services/cover_asset_resolver.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/exercise_visual.dart';
import 'package:fitstreak/widgets/mascot_companion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    CoverAssetResolver.setCachedAssetsForTest(null);
    ExerciseVisual.setCachedAssetsForTest(null);
  });

  test('CoverAssetResolver.mascotPose находит webp/png и возвращает null при отсутствии', () async {
    CoverAssetResolver.setCachedAssetsForTest({
      'assets/mascot/bear_victory.webp',
      'assets/mascot/bear_league.png',
    });

    expect(
      await CoverAssetResolver.mascotPose('bear_victory'),
      'assets/mascot/bear_victory.webp',
    );
    expect(
      await CoverAssetResolver.mascotPose('bear_league'),
      'assets/mascot/bear_league.png',
    );
    expect(await CoverAssetResolver.mascotPose('bear_freeze'), isNull);
  });

  testWidgets('MascotCompanion показывает fallback, если файл позы не загружен', (
    tester,
  ) async {
    CoverAssetResolver.setCachedAssetsForTest(const {});

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: MascotCompanion(
            pose: 'bear_league',
            size: 100,
            fallback: Icon(Icons.emoji_events_rounded, key: Key('fb_icon')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fb_icon')), findsOneWidget);
  });

  testWidgets('ExerciseVisual применяет антибликовый ColorFiltered к RepDB в тёмной теме и не трогает анимированный WebP', (
    tester,
  ) async {
    ExerciseVisual.setCachedAssetsForTest({
      'assets/exercises/plank_start.webp',
      'assets/exercises/plank_peak.webp',
      'assets/exercises/prone_y_raises_anim.webp',
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: Column(
            children: [
              ExerciseVisual(
                exerciseId: 'plank',
                accentColor: AppColors.primary,
                isAnimating: false,
                circular: true,
                size: 160,
              ),
              ExerciseVisual(
                exerciseId: 'prone_y_raises',
                accentColor: AppColors.primary,
                isAnimating: false,
                circular: true,
                size: 160,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    // Ровно 1 ColorFiltered (только на RepDB webp, а не на тёмном анимированном WebP)
    expect(find.byType(ColorFiltered), findsOneWidget);
  });
}