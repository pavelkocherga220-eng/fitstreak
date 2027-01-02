part of 'path_screen.dart';

/// Полноразмерная редакционная карточка «Урок на сегодня».
class _EditorialHeroCard extends StatefulWidget {
  final Course course;
  final WorkoutLesson lesson;
  final int dayNumber;
  final int totalDays;
  final bool isCourseCompleted;
  final bool nextProLocked;
  final VoidCallback onPickCourse;
  final VoidCallback onPreview;
  final VoidCallback onStart;

  const _EditorialHeroCard({
    required this.course,
    required this.lesson,
    required this.dayNumber,
    required this.totalDays,
    required this.isCourseCompleted,
    required this.nextProLocked,
    required this.onPickCourse,
    required this.onPreview,
    required this.onStart,
  });

  @override
  State<_EditorialHeroCard> createState() => _EditorialHeroCardState();
}

class _EditorialHeroCardState extends State<_EditorialHeroCard> {
  String? _coverPath;

  @override
  void initState() {
    super.initState();
    _loadCover();
  }

  @override
  void didUpdateWidget(covariant _EditorialHeroCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.id != widget.course.id) {
      _loadCover();
    }
  }

  Future<void> _loadCover() async {
    final path = await CoverAssetResolver.courseCover(widget.course.id);
    if (mounted) setState(() => _coverPath = path);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final accent = widget.isCourseCompleted ? c.success : c.primary;
    final hasCover = _coverPath != null;
    final onPhoto = hasCover || isDark;

    final cardColor = hasCover
        ? const Color(0xFF12151C)
        : (isDark ? const Color(0xFF181B22) : c.surface);

    final borderColor = hasCover
        ? Colors.white.withValues(alpha: 0.10)
        : (isDark
              ? Colors.white.withValues(alpha: 0.10)
              : accent.withValues(alpha: 0.18));

    final shadows = hasCover || isDark
        ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.34),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ]
        : [
            BoxShadow(
              color: accent.withValues(alpha: 0.10),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            const BoxShadow(
              color: Color(0x0D0F172A),
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ];

    return Container(
      constraints: hasCover ? const BoxConstraints(minHeight: 260) : null,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: cardColor,
        border: Border.all(color: borderColor, width: 1),
        boxShadow: shadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. Фон: фото-обложка либо адаптивный студийный фон (Dark glass / Light airy)
          Positioned.fill(
            child: hasCover
                ? Image.asset(_coverPath!, fit: BoxFit.cover)
                : _EditorialStudioBackdrop(
                    accent: accent,
                    dayNumber: widget.dayNumber,
                    isDark: isDark,
                  ),
          ),

          // 2. Затемнение только для фото-обложки, чтобы текст всегда читался контрастно
          if (hasCover)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.36, 0.72, 1.0],
                    colors: [
                      Colors.black.withValues(alpha: 0.30),
                      Colors.black.withValues(alpha: 0.25),
                      const Color(0xFF0E1015).withValues(alpha: 0.88),
                      const Color(0xFF0B0D11),
                    ],
                  ),
                ),
              ),
            ),

          // 3. Контент карточки
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Верхний ряд: пилл «УРОК НА СЕГОДНЯ» + переключатель курса + мини-значок медведя
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: onPhoto ? 0.18 : 0.11),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accent.withValues(alpha: onPhoto ? 0.50 : 0.35),
                        ),
                      ),
                      child: Text(
                        widget.isCourseCompleted
                            ? s.t('КУРС ПРОЙДЕН', 'COURSE COMPLETE')
                            : s.t('УРОК НА СЕГОДНЯ', "TODAY'S LESSON"),
                        style: TextStyle(
                          color: onPhoto
                              ? Color.lerp(accent, Colors.white, 0.28)
                              : accent,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: InkWell(
                          onTap: widget.onPickCourse,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: onPhoto
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : c.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: onPhoto
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : c.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.course.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: onPhoto
                                          ? Colors.white
                                          : c.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: onPhoto
                                      ? Colors.white70
                                      : c.textSecondary,
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: onPhoto
                            ? Colors.white.withValues(alpha: 0.10)
                            : c.surfaceElevated,
                        border: Border.all(
                          color: accent.withValues(alpha: 0.55),
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(
                              alpha: isDark ? 0.22 : 0.12,
                            ),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: MascotCompanion(
                          pose: 'bear_icon',
                          size: 32,
                          animate: true,
                          interactive: true,
                          showFloatingBubble: true,
                          fit: BoxFit.cover,
                          fallback: Icon(
                            Icons.pets_rounded,
                            size: 16,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                SizedBox(height: hasCover ? 48 : 16),

                // Информация об уроке и старт
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t(
                        'ДЕНЬ ${widget.dayNumber} ИЗ ${widget.totalDays}',
                        'DAY ${widget.dayNumber} OF ${widget.totalDays}',
                      ),
                      style: TextStyle(
                        color: accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      widget.isCourseCompleted
                          ? s.t('Курс полностью пройден!', 'Course Completed!')
                          : widget.lesson.title,
                      style: TextStyle(
                        color: onPhoto ? Colors.white : c.textPrimary,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Чипы метаданных
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _GlassMetaPill(
                          icon: Icons.schedule_rounded,
                          label: s.t(
                            '${widget.lesson.estimatedMinutes} мин',
                            '${widget.lesson.estimatedMinutes} min',
                          ),
                          onPhoto: onPhoto,
                        ),
                        _GlassMetaPill(
                          icon: Icons.format_list_bulleted_rounded,
                          label: s.exercisesCount(widget.lesson.steps.length),
                          onTap: widget.onPreview,
                          onPhoto: onPhoto,
                        ),
                        _GlassMetaPill(
                          label: '+${widget.lesson.xpReward} XP',
                          accent: accent,
                          onPhoto: onPhoto,
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Главная кнопка + круглая кнопка предпросмотра упражнений
                    Row(
                      children: [
                        Expanded(
                          child: Tactile3DButton(
                            onPressed: widget.isCourseCompleted
                                ? widget.onPickCourse
                                : widget.onStart,
                            color: accent,
                            height: 50,
                            borderRadius: 18,
                            icon: widget.isCourseCompleted
                                ? Icons.explore_rounded
                                : (widget.nextProLocked
                                    ? Icons.workspace_premium_rounded
                                    : Icons.play_arrow_rounded),
                            label: widget.isCourseCompleted
                                ? s.t('Выбрать новый курс', 'Choose Course')
                                : (widget.nextProLocked
                                    ? s.t('Открыть с Pro', 'Continue with Pro')
                                    : s.t('Начать урок', 'Start Lesson')),
                          ),
                        ),
                        if (!widget.isCourseCompleted) ...[
                          const SizedBox(width: 10),
                          Tooltip(
                            message: s.t('Программа урока', 'Lesson Briefing'),
                            child: InkWell(
                              onTap: widget.onPreview,
                              customBorder: const CircleBorder(),
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: onPhoto
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : c.surfaceElevated,
                                  border: Border.all(
                                    color: onPhoto
                                        ? Colors.white.withValues(alpha: 0.16)
                                        : c.border,
                                  ),
                                ),
                                child: Icon(
                                  Icons.format_list_bulleted_rounded,
                                  color: onPhoto ? Colors.white : c.textPrimary,
                                  size: 21,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Студийный адаптивный фон карточки «Урок на сегодня» (Dark glass + Light airy).
class _EditorialStudioBackdrop extends StatelessWidget {
  final Color accent;
  final int dayNumber;
  final bool isDark;

  const _EditorialStudioBackdrop({
    required this.accent,
    required this.dayNumber,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final baseColor = isDark ? const Color(0xFF181B22) : Colors.white;
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          decoration: BoxDecoration(
            color: baseColor,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0.0, 0.55, 1.0],
              colors: [
                accent.withValues(alpha: isDark ? 0.15 : 0.09),
                baseColor.withValues(alpha: isDark ? 0.96 : 0.98),
                baseColor,
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 8,
          child: Text(
            dayNumber.toString().padLeft(2, '0'),
            style: TextStyle(
              color: (isDark ? Colors.white : accent).withValues(alpha: 0.03),
              fontSize: 96,
              fontWeight: FontWeight.w900,
              height: 0.9,
              letterSpacing: -5,
            ),
          ),
        ),
      ],
    );
  }
}

class _GlassMetaPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color? accent;
  final VoidCallback? onTap;
  final bool onPhoto;

  const _GlassMetaPill({
    this.icon,
    required this.label,
    this.accent,
    this.onTap,
    required this.onPhoto,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final bgColor = accent != null
        ? accent!.withValues(alpha: onPhoto ? 0.18 : 0.11)
        : (onPhoto ? Colors.white.withValues(alpha: 0.08) : c.surfaceElevated);
    final borderColor = accent != null
        ? accent!.withValues(alpha: onPhoto ? 0.42 : 0.34)
        : (onPhoto ? Colors.white.withValues(alpha: 0.12) : c.border);
    final iconColor = accent ?? (onPhoto ? Colors.white70 : c.textSecondary);
    final textColor = accent != null
        ? (onPhoto ? Color.lerp(accent, Colors.white, 0.25) : accent)
        : (onPhoto ? Colors.white : c.textPrimary);

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: pill,
    );
  }
}
