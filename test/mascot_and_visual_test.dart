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

  test('CoverAssetResolver.mascotPose находит все 6 поз v2.0 и bear_icon', () async {
    const poses = [
      'bear_welcome',
      'bear_ready',
      'bear_victory',
      'bear_urgent',
      'bear_freeze',
      'bear_sad',
      'bear_icon',
    ];
    CoverAssetResolver.setCachedAssetsForTest({
      for (final p in poses) 'assets/mascot/$p.webp',
    });

    for (final p in poses) {
      expect(
        await CoverAssetResolver.mascotPose(p),
        'assets/mascot/$p.webp',
        reason: 'expected asset for $p',
      );
    }
  });

  test('CoverAssetResolver.milestoneVictoryBackground возвращает фон строго для вех {14, 30, 60, 100}', () async {
    CoverAssetResolver.setCachedAssetsForTest({
      'assets/victory/milestone_14.webp',
      'assets/victory/milestone_30.webp',
      'assets/victory/milestone_60.webp',
      'assets/victory/milestone_100.webp',
      'assets/victory/victory_general.webp',
    });

    for (final m in const [14, 30, 60, 100]) {
      expect(
        await CoverAssetResolver.milestoneVictoryBackground(m),
        'assets/victory/milestone_$m.webp',
        reason: 'milestone $m should resolve',
      );
    }
    for (final nonMilestone in const [0, 1, 3, 7, 13, 15, 29, 31, 59, 61, 99, 101]) {
      expect(
        await CoverAssetResolver.milestoneVictoryBackground(nonMilestone),
        isNull,
        reason: 'non-milestone $nonMilestone must return null',
      );
    }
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