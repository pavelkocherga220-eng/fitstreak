import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_strings.dart';
import '../models/cosmetic_item.dart';
import '../models/workout_effort.dart';
import '../providers/streak_provider.dart';
import '../services/analytics_service.dart';
import '../services/cover_asset_resolver.dart';
import '../services/error_reporter.dart';
import '../services/paywall_navigator.dart';
import '../services/remote_config_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import 'cosmetic_backgrounds.dart';
import 'mascot_companion.dart';
import 'muscle_map_widget.dart';

export '../models/workout_effort.dart' show EffortTracker, WorkoutEffort;

/// Кинематографичный сторис-постер победы (Вариант 2 — стиль Nike / Peloton).
/// Поддерживает кастомные фоны из assets/victory/ или встроенный объёмный прожектор.
class VictoryStoryCard extends StatelessWidget {
  final int streakCount;
  final bool isWeeklyStreak;
  final String title;
  final String subtitle;
  final String durationValue;
  final String xpValue;
  final String thirdValue;
  final String thirdLabel;
  final Set<MuscleRegion> activeRegions;
  final String? backgroundAssetPath;
  final String? victoryBgId;
  final String? frameId;
  final String? mascotLookId;

  const VictoryStoryCard({
    super.key,
    required this.streakCount,
    required this.isWeeklyStreak,
    required this.title,
    required this.subtitle,
    required this.durationValue,
    required this.xpValue,
    required this.thirdValue,
    required this.thirdLabel,
    this.activeRegions = const {},
    this.backgroundAssetPath,
    this.victoryBgId,
    this.frameId,
    this.mascotLookId,
  });

  static const Set<int> milestoneBadges = {3, 7, 14, 30, 60, 100};

  String _streakCaption(AppStrings s) {
    if (isWeeklyStreak) {
      if (s.isEn) return streakCount == 1 ? 'WEEK IN A ROW' : 'WEEKS IN A ROW';
      final mod10 = streakCount % 10;
      final mod100 = streakCount % 100;
      if (mod10 == 1 && mod100 != 11) return 'НЕДЕЛЯ ПОДРЯД';
      if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
        return 'НЕДЕЛИ ПОДРЯД';
      }
      return 'НЕДЕЛЬ ПОДРЯД';
    }
    if (s.isEn) return streakCount == 1 ? 'DAY IN A ROW' : 'DAYS IN A ROW';
    final mod10 = streakCount % 10;
    final mod100 = streakCount % 100;
    if (mod10 == 1 && mod100 != 11) return 'ДЕНЬ ПОДРЯД';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return 'ДНЯ ПОДРЯД';
    }
    return 'ДНЕЙ ПОДРЯД';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final primary = context.appColors.primary;
    final hasCustomBg = victoryBgId != null && victoryBgId!.isNotEmpty;
    final hasMilestoneBg = !hasCustomBg && backgroundAssetPath != null;
    final frameItem = cosmeticById(frameId);
    final hasFrame =
        frameItem != null && frameItem.slot == CosmeticSlot.frame;

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: const Color(0xFF0E1015),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.16),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. Фон: выбранный фон из Гардероба имеет приоритет над авто-фоном вехи,
          // иначе реальная картинка из assets/victory/ или объёмный прожектор
          Positioned.fill(
            child: hasCustomBg
                ? VictoryBackgroundLayer(bgId: victoryBgId!)
                : (hasMilestoneBg
                    ? Image.asset(backgroundAssetPath!, fit: BoxFit.cover)
                    : CustomPaint(
                        painter: _CinematicSpotlightPainter(primary: primary),
                      )),
          ),

          Positioned(
            right: 8,
            top: 36,
            child: MascotCompanion(
              pose: 'bear_victory',
              lookId: mascotLookId,
              size: 152,
              animate: false,
              fallback: const SizedBox.shrink(),
            ),
          ),

          // 2. Градиент для безупречного контраста типографики
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.45, 0.78, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: hasMilestoneBg ? 0.25 : 0.05),
                    Colors.black.withValues(alpha: hasMilestoneBg ? 0.35 : 0.15),
                    const Color(0xFF0C0E13).withValues(alpha: 0.90),
                    const Color(0xFF0A0C10),
                  ],
                ),
              ),
            ),
          ),

          // 3. Редакционная типографика постера
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t(
                    'FITSTREAK · ТРЕНИРОВКА ВЫПОЛНЕНА',
                    'FITSTREAK · WORKOUT COMPLETE',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),

                const SizedBox(height: 28),

                // Крупная журнальная цифра стрика + векторный бейдж вехи
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$streakCount',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 78,
                            fontWeight: FontWeight.w900,
                            height: 0.92,
                            letterSpacing: -3.5,
                            shadows: [
                              Shadow(
                                color: primary.withValues(alpha: 0.35),
                                blurRadius: 24,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (milestoneBadges.contains(streakCount)) ...[
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: SvgPicture.asset(
                          'assets/badges/milestone_$streakCount.svg',
                          key: Key('victory_milestone_badge_$streakCount'),
                          width: 44,
                          height: 44,
                          semanticsLabel: s.t(
                            'Бейдж вехи $streakCount',
                            'Milestone $streakCount badge',
                          ),
                          placeholderBuilder: (_) => const Icon(
                            Icons.workspace_premium_rounded,
                            color: AppColors.warning,
                            size: 36,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _streakCaption(s),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                    height: 1.05,
                  ),
                ),

                const SizedBox(height: 26),

                // Статус серии + название тренировки
                Row(
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      color: primary,
                      size: 14,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        s.t('СЕРИЯ ПРОДОЛЖАЕТСЯ', 'STREAK ALIVE'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.62),
                    fontSize: 13,
                  ),
                ),

                const SizedBox(height: 18),

                // Стеклянная 3-колоночная плашка итогов
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.11),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _PosterMetric(
                          value: durationValue,
                          label: s.t('Время', 'Time'),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 28,
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                      Expanded(
                        child: _PosterMetric(
                          value: xpValue,
                          valueColor: primary,
                          label: s.t('Опыт', 'XP'),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 28,
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                      Expanded(
                        child: _PosterMetric(
                          value: thirdValue,
                          label: thirdLabel,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!hasFrame) return card;

    return Container(
      key: Key('victory_frame_border_${frameItem.id}'),
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26.5),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: frameItem.gradientColors,
        ),
        boxShadow: [
          BoxShadow(
            color: frameItem.gradientColors.first.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: card,
    );
  }
}

class _CinematicSpotlightPainter extends CustomPainter {
  final Color primary;

  const _CinematicSpotlightPainter({required this.primary});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final highlight = Color.lerp(primary, Colors.white, 0.36) ?? primary;

    // 1. Глубокий фон обсидиана
    canvas.drawRect(rect, Paint()..color = const Color(0xFF0E1015));

    // 2. Диагональный луч тёплого прожектора из правого верхнего угла
    final beamPath = Path()
      ..moveTo(size.width * 0.45, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.58)
      ..lineTo(size.width * 0.08, size.height * 0.82)
      ..close();
    final beamPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          highlight.withValues(alpha: 0.34),
          primary.withValues(alpha: 0.22),
          primary.withValues(alpha: 0.0),
        ],
      ).createShader(rect);
    canvas.drawPath(beamPath, beamPaint);

    // 3. Мягкое радиальное свечение акцента у верхнего правого края
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.75, -0.75),
        radius: 1.0,
        colors: [
          primary.withValues(alpha: 0.42),
          highlight.withValues(alpha: 0.12),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, glowPaint);

    // 4. Деликатные парящие микро-искры
    const sparks = [
      (0.74, 0.18, 2.2, 0.65),
      (0.86, 0.28, 1.5, 0.45),
      (0.64, 0.34, 1.8, 0.50),
      (0.82, 0.44, 2.4, 0.38),
      (0.54, 0.24, 1.3, 0.40),
      (0.90, 0.14, 1.7, 0.55),
      (0.68, 0.50, 1.4, 0.30),
    ];
    for (final sp in sparks) {
      canvas.drawCircle(
        Offset(size.width * sp.$1, size.height * sp.$2),
        sp.$3,
        Paint()..color = highlight.withValues(alpha: sp.$4),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CinematicSpotlightPainter oldDelegate) =>
      oldDelegate.primary != primary;
}

class _PosterMetric extends StatelessWidget {
  final String value;
  final Color? valueColor;
  final String label;

  const _PosterMetric({
    required this.value,
    this.valueColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: valueColor ?? Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.56),
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Полный экран завершения тренировки (Вариант 2):
/// Кинематографичный сторис-постер + чек-ин «Как ощущения?» + заметка в шапке + «Поделиться» и «Готово».
class VictoryScreenBody extends ConsumerStatefulWidget {
  final int streakCount;
  final bool isWeeklyStreak;
  final String title;
  final String subtitle;
  final String durationValue;
  final String xpValue;
  final String thirdValue;
  final String thirdLabel;
  final Set<MuscleRegion> activeRegions;
  final String workoutType;
  final bool leveledUp;
  final int currentLevel;
  final bool showNoteField;
  final String? proUpsellCourseTitle;
  final int? proUpsellRemainingDays;
  final VoidCallback? onOpenProUpsell;
  final Future<void> Function(String note)? onSaveNote;
  final void Function(String note, WorkoutEffort effort) onDone;

  const VictoryScreenBody({
    super.key,
    required this.streakCount,
    required this.isWeeklyStreak,
    required this.title,
    required this.subtitle,
    required this.durationValue,
    required this.xpValue,
    required this.thirdValue,
    required this.thirdLabel,
    this.activeRegions = const {},
    this.workoutType = '',
    this.leveledUp = false,
    this.currentLevel = 1,
    this.showNoteField = false,
    this.proUpsellCourseTitle,
    this.proUpsellRemainingDays,
    this.onOpenProUpsell,
    this.onSaveNote,
    required this.onDone,
  });

  @override
  ConsumerState<VictoryScreenBody> createState() => _VictoryScreenBodyState();
}

class _VictoryScreenBodyState extends ConsumerState<VictoryScreenBody> {
  final GlobalKey _posterKey = GlobalKey();
  WorkoutEffort _effort = WorkoutEffort.justRight;
  String _note = '';
  bool _sharing = false;
  bool _isFinishing = false;
  List<WorkoutEffort> _recentEfforts = const [];
  String? _bgPath;

  @override
  void initState() {
    super.initState();
    _checkEffortHistory();
    _loadVictoryBackground();
  }

  Future<void> _loadVictoryBackground() async {
    final path = await CoverAssetResolver.milestoneVictoryBackground(
      widget.streakCount,
    );
    if (mounted) setState(() => _bgPath = path);
  }

  Future<void> _checkEffortHistory() async {
    final stateEfforts = ref.read(streakProvider).recentEfforts;
    final recent = stateEfforts.isNotEmpty
        ? stateEfforts
        : await EffortTracker.loadRecent();
    if (!mounted) return;
    setState(() {
      _recentEfforts = recent;
    });
  }

  Future<void> _openNoteSheet() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final ctrl = TextEditingController(text: _note);
    final saved = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              s.t('Заметка к тренировке', 'Workout Note'),
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLines: 3,
              minLines: 2,
              style: TextStyle(color: c.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: s.t(
                  'Как прошла тренировка? (необязательно)',
                  'How did it go? (optional)',
                ),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () => Navigator.pop(sheetCtx, ctrl.text),
              child: Text(s.t('Сохранить', 'Save')),
            ),
          ],
        ),
      ),
    );
    unawaited(Future.delayed(const Duration(milliseconds: 350), ctrl.dispose));
    if (saved != null && mounted) {
      setState(() => _note = saved.trim());
    }
  }

  static const Set<int> _milestones = {3, 7, 14, 30, 60, 100};

  Future<void> _sharePoster() async {
    if (_sharing) return;
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    HapticFeedback.mediumImpact();

    if (kIsWeb) {
      unawaited(AnalyticsService.logVictoryShared(streakCount: widget.streakCount));
      await Share.share(
        s.t(
          'FitStreak: ${widget.title} выполнена! Серия: ${widget.streakCount}',
          'FitStreak: ${widget.title} complete! Streak: ${widget.streakCount}',
        ),
      );
      return;
    }

    setState(() => _sharing = true);
    try {
      final boundary = _posterKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/fitstreak_victory_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes, flush: true);

      unawaited(AnalyticsService.logVictoryShared(streakCount: widget.streakCount));
      await Share.shareXFiles(
        [XFile(file.path)],
        text: s.t(
          'Тренировка в FitStreak выполнена! ${widget.xpValue}',
          'Workout completed in FitStreak! ${widget.xpValue}',
        ),
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'VictoryStoryCard.sharePoster',
      );
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              s.t(
                'Не удалось подготовить карточку для отправки.',
                'Could not prepare the share card.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _finish() async {
    if (_isFinishing) return;
    _isFinishing = true;
    HapticFeedback.lightImpact();
    try {
      await ref.read(streakProvider.notifier).recordWorkoutEffort(_effort);
      final trimmedNote = _note.trim();
      if (widget.onSaveNote != null && trimmedNote.isNotEmpty) {
        await widget.onSaveNote!(trimmedNote);
      }
      if (!mounted) return;
      widget.onDone(trimmedNote, _effort);
    } catch (e, stack) {
      _isFinishing = false;
      ErrorReporter.record(e, stack, reason: 'VictoryScreenBody._finish');
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final hasProAccess = ref.watch(hasProAccessProvider);
    final projectedEfforts = [..._recentEfforts, _effort];
    final showHardHint = EffortTracker.shouldSuggestEasierPace(projectedEfforts);
    final showEasyHint = EffortTracker.shouldSuggestHarderPace(projectedEfforts);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_finish());
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          backgroundColor: c.bg,
          leading: IconButton(
            tooltip: s.t('Закрыть', 'Close'),
            icon: Icon(Icons.close_rounded, color: c.textSecondary),
            onPressed: _finish,
          ),
        title: Text(
          s.t('Итоги', 'Summary'),
          style: TextStyle(
            color: c.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: true,
        actions: [
          if (widget.showNoteField)
            TextButton.icon(
              onPressed: _openNoteSheet,
              icon: Icon(
                _note.isNotEmpty
                    ? Icons.edit_note_rounded
                    : Icons.note_add_outlined,
                size: 18,
                color: _note.isNotEmpty ? c.primary : c.textSecondary,
              ),
              label: Text(
                s.t('Заметка', 'Note'),
                style: TextStyle(
                  color: _note.isNotEmpty ? c.primary : c.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Кинематографичный сторис-постер (3x PNG при шаринге)
              RepaintBoundary(
                key: _posterKey,
                child: VictoryStoryCard(
                  streakCount: widget.streakCount,
                  isWeeklyStreak: widget.isWeeklyStreak,
                  title: widget.title,
                  subtitle: widget.subtitle,
                  durationValue: widget.durationValue,
                  xpValue: widget.xpValue,
                  thirdValue: widget.thirdValue,
                  thirdLabel: widget.thirdLabel,
                  activeRegions: widget.activeRegions,
                  backgroundAssetPath: _bgPath,
                  victoryBgId: ref.watch(
                    streakProvider.select((st) => st.equippedVictoryBgId),
                  ),
                  frameId: ref.watch(
                    streakProvider.select((st) => st.equippedFrameId),
                  ),
                  mascotLookId: ref.watch(
                    streakProvider.select((st) => st.equippedMascotLookId),
                  ),
                ),
              ),

              if (widget.leveledUp) ...[
                const SizedBox(height: 12),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  borderColor: c.success,
                  backgroundColor: c.success.withValues(alpha: 0.10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.trending_up_rounded, color: c.success),
                      const SizedBox(width: 8),
                      Text(
                        s.t(
                          'Новый уровень: ${widget.currentLevel}',
                          'Level Up: ${widget.currentLevel}',
                        ),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // 2. Чек-ин «Как ощущения?»
              Text(
                s.t('Как ощущения?', 'How did it feel?'),
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _EffortPill(
                      label: s.t('Легко', 'Easy'),
                      selected: _effort == WorkoutEffort.easy,
                      accent: const Color(0xFF38BDF8),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _effort = WorkoutEffort.easy);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _EffortPill(
                      label: s.t('В самый раз', 'Just right'),
                      selected: _effort == WorkoutEffort.justRight,
                      accent: c.success,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _effort = WorkoutEffort.justRight);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _EffortPill(
                      label: s.t('Тяжело', 'Tough'),
                      selected: _effort == WorkoutEffort.hard,
                      accent: c.warning,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _effort = WorkoutEffort.hard);
                      },
                    ),
                  ),
                ],
              ),

              if (showHardHint) ...[
                const SizedBox(height: 10),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  borderColor: c.warning.withValues(alpha: 0.45),
                  backgroundColor: c.warning.withValues(alpha: 0.08),
                  child: Row(
                    children: [
                      Icon(Icons.spa_outlined, color: c.warning, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.t(
                            'Облегчить сегодня: в следующий раз попробуйте кнопку «Упростить» в программе урока — сохраним ритм без перегрузки.',
                            'Ease off today: next time try the "Simplify" button in the lesson briefing to stay consistent without burnout.',
                          ),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (showEasyHint) ...[
                const SizedBox(height: 10),
                AppCard(
                  onTap: hasProAccess
                      ? null
                      : () => PaywallNavigator.open(
                            context,
                            ref,
                            trigger: PaywallTrigger.smartCoach,
                          ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  borderColor: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                  backgroundColor:
                      const Color(0xFF38BDF8).withValues(alpha: 0.08),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.trending_up_rounded,
                        color: Color(0xFF38BDF8),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hasProAccess
                              ? s.t(
                                  'Умный коуч: 3 лёгкие тренировки подряд — пора повысить темп на следующем уроке!',
                                  'Smart Coach: 3 easy workouts in a row — ready to raise the pace next session!',
                                )
                              : s.t(
                                  'Умный коуч: авто-повышение темпа доступно в FitStreak Pro.',
                                  'Smart Coach: automatic pace-up is available in FitStreak Pro.',
                                ),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (!hasProAccess)
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF38BDF8),
                          size: 18,
                        ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              if (widget.proUpsellCourseTitle != null &&
                  widget.onOpenProUpsell != null) ...[
                _ProCourseDay1UpsellCard(
                  courseTitle: widget.proUpsellCourseTitle!,
                  remainingDays: widget.proUpsellRemainingDays ?? 1,
                  onTap: widget.onOpenProUpsell!,
                ),
                const SizedBox(height: 14),
              ],

              if (_milestones.contains(widget.streakCount)) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: c.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 16,
                        color: c.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          s.t(
                            'Веха: ${widget.streakCount} дн. подряд — сохрани в сторис!',
                            'Milestone: ${widget.streakCount}-day streak — share to Stories!',
                          ),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // 3. Главная кнопка шаринга + лёгкая текстовая «Готово»
              ElevatedButton.icon(
                onPressed: _sharing ? null : _sharePoster,
                icon: _sharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.ios_share_rounded, size: 19),
                label: Text(s.t('Поделиться в сторис', 'Share to Stories')),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: _finish,
                style: TextButton.styleFrom(
                  minimumSize: const Size(double.infinity, 46),
                ),
                child: Text(
                  s.t('Готово', 'Done'),
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

class _EffortPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _EffortPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? accent : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? accent : c.border,
            width: selected ? 1.5 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.30),
                    blurRadius: 12,
                  ),
                ]
              : null,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, color: Colors.white, size: 14),
                const SizedBox(width: 4),
              ],
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? Colors.white : c.textSecondary,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}

class _ProCourseDay1UpsellCard extends StatelessWidget {
  final String courseTitle;
  final int remainingDays;
  final VoidCallback onTap;

  const _ProCourseDay1UpsellCard({
    required this.courseTitle,
    required this.remainingDays,
    required this.onTap,
  });

  static const Color _proGoldDark = Color(0xFFF5B731);
  static const Color _proGoldLight = Color(0xFFB45309);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final proGold = context.isDarkTheme ? _proGoldDark : _proGoldLight;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      borderColor: proGold.withValues(alpha: 0.55),
      backgroundColor: proGold.withValues(alpha: 0.10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: proGold.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.workspace_premium_rounded,
              color: proGold,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t(
                    'День 1 в «$courseTitle» пройден!',
                    'Day 1 of $courseTitle complete!',
                  ),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Builder(
                  builder: (_) {
                    final trialDays =
                        RemoteConfigService.current.paywallTrialDays;
                    return Text(
                      trialDays > 0
                          ? s.t(
                              'Открой остальные $remainingDays дн. курса · $trialDays дней бесплатно',
                              'Unlock the remaining $remainingDays days · $trialDays days free',
                            )
                          : s.t(
                              'Открой остальные $remainingDays дн. курса с FitStreak Pro',
                              'Unlock the remaining $remainingDays days with FitStreak Pro',
                            ),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward_ios_rounded, size: 15, color: proGold),
        ],
      ),
    );
  }
}