part of 'path_screen.dart';

class _CourseShowcaseCard extends StatelessWidget {
  static const Color _proGoldDark = Color(0xFFF5B731);
  static const Color _proGoldLight = Color(0xFFB45309);

  final Course course;
  final String? coverPath;
  final bool isActive;
  final bool isProUser;
  final bool showProBadges;
  final int doneCount;
  final VoidCallback onTap;

  const _CourseShowcaseCard({
    required this.course,
    required this.coverPath,
    required this.isActive,
    required this.isProUser,
    this.showProBadges = true,
    required this.doneCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final hasCover = coverPath != null;
    final onPhoto = hasCover || isDark;
    final total = course.lessons.length;
    final ratio = total > 0 ? (doneCount / total).clamp(0.0, 1.0) : 0.0;

    final String badgeLabel;
    final Color badgeBg;
    final Color badgeBorder;
    final Color badgeText;

    if (isActive) {
      badgeLabel = s.t('Активный', 'Active');
      badgeBg = c.success.withValues(alpha: onPhoto ? 0.22 : 0.14);
      badgeBorder = c.success.withValues(alpha: 0.55);
      badgeText = onPhoto ? Color.lerp(c.success, Colors.white, 0.25)! : c.success;
    } else if (!showProBadges || !course.isPro) {
      badgeLabel = s.t('Бесплатно', 'Free');
      badgeBg = onPhoto
          ? Colors.white.withValues(alpha: 0.12)
          : c.surfaceElevated;
      badgeBorder = onPhoto ? Colors.white.withValues(alpha: 0.22) : c.border;
      badgeText = onPhoto ? Colors.white : c.textSecondary;
    } else if (!isProUser) {
      final proGold = onPhoto ? _proGoldDark : _proGoldLight;
      badgeLabel = s.t('День 1 бесплатно · PRO', 'Day 1 Free · PRO');
      badgeBg = proGold.withValues(alpha: 0.18);
      badgeBorder = proGold.withValues(alpha: 0.50);
      badgeText = proGold;
    } else {
      final proGold = onPhoto ? _proGoldDark : _proGoldLight;
      badgeLabel = 'PRO';
      badgeBg = proGold.withValues(alpha: 0.18);
      badgeBorder = proGold.withValues(alpha: 0.50);
      badgeText = proGold;
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: hasCover
            ? const Color(0xFF12151C)
            : (isDark ? c.surface : c.surface),
        border: Border.all(
          color: isActive
              ? c.success.withValues(alpha: 0.65)
              : (onPhoto ? Colors.white.withValues(alpha: 0.10) : c.border),
          width: isActive ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.26)
                : const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (hasCover) ...[
            Positioned.fill(
              child: Image.asset(coverPath!, fit: BoxFit.cover),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.62, 1.0],
                    colors: [
                      const Color(0xFF0C0E14).withValues(alpha: 0.94),
                      const Color(0xFF0D1017).withValues(alpha: 0.80),
                      const Color(0xFF0B0D12).withValues(alpha: 0.58),
                    ],
                  ),
                ),
              ),
            ),
          ],
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            course.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onPhoto ? Colors.white : c.textPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: badgeBorder),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              color: badgeText,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      course.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: onPhoto
                            ? Colors.white.withValues(alpha: 0.78)
                            : c.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: onPhoto
                                ? Colors.white.withValues(alpha: 0.10)
                                : c.surfaceElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: onPhoto
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : c.border,
                            ),
                          ),
                          child: Text(
                            '${s.lessonsCount(total)} · ${CourseProgressHelper.localizedLevel(course.level, s)}',
                            style: TextStyle(
                              color: onPhoto ? Colors.white : c.textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (doneCount > 0) ...[
                          Text(
                            '$doneCount/$total',
                            style: TextStyle(
                              color: c.success,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Icon(
                          Icons.chevron_right_rounded,
                          color: onPhoto ? Colors.white70 : c.textMuted,
                          size: 20,
                        ),
                      ],
                    ),
                    if (doneCount > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 4,
                          backgroundColor: onPhoto
                              ? Colors.white.withValues(alpha: 0.14)
                              : c.surfaceElevated,
                          valueColor: AlwaysStoppedAnimation<Color>(c.success),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
