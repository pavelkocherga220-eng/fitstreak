import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../models/league_division.dart';
import '../providers/auth_provider.dart';
import '../providers/streak_provider.dart';
import '../services/error_reporter.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_button.dart';

class LeagueScreen extends ConsumerStatefulWidget {
  final Color primaryColor;
  final Color secondaryColor;

  const LeagueScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  ConsumerState<LeagueScreen> createState() => _LeagueScreenState();
}

class _LeagueScreenState extends ConsumerState<LeagueScreen> {
  Stream<QuerySnapshot>? _leaderboardStream;
  String? _cachedDivision;
  Object? _lastReportedError;
  bool _signingIn = false;

  Stream<QuerySnapshot> _streamForDivision(String division) {
    if (_leaderboardStream == null || _cachedDivision != division) {
      _cachedDivision = division;
      _lastReportedError = null;
      _leaderboardStream = FirebaseFirestore.instance
          .collection('leaderboard')
          .where('division', isEqualTo: division)
          .orderBy('weekly_xp', descending: true)
          .limit(30)
          .snapshots();
    }
    return _leaderboardStream!;
  }

  List<LeagueDivision> _orderedDivisions(LeagueDivision current) {
    var first = current;
    while (first.previous != null) {
      first = first.previous!;
    }
    final list = <LeagueDivision>[first];
    while (list.last.next != null) {
      list.add(list.last.next!);
    }
    return list;
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'A';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Future<void> _signInWithGoogle() async {
    if (_signingIn) return;
    if (!ref.read(storeConfigProvider).isGooglePlay) return;
    setState(() => _signingIn = true);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await ref.read(authServiceProvider).signInWithGoogle();
      if (!mounted) return;
      if (!res.isSuccess) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              s.t(
                'Вход не выполнен. Попробуйте ещё раз.',
                'Sign-in failed. Please try again.',
              ),
            ),
          ),
        );
        return;
      }
      await ref.read(streakProvider.notifier).loadFromCloud();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t('Вы вошли в лигу!', 'Welcome to the league!'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final division = LeagueDivision.fromId(state.leagueDivision);
    final allDivisions = _orderedDivisions(division);
    final currentIndex = allDivisions
        .indexOf(division)
        .clamp(0, allDivisions.length - 1);
    final ladderProgress = allDivisions.length <= 1
        ? 1.0
        : (currentIndex + 1) / allDivisions.length;
    final timeLeft = LeagueDivision.formatCountdown(
      LeagueDivision.timeUntilWeekEnd(DateTime.now()),
      isEn: s.isEn,
    );

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.tabLeague),
        actions: [
          _LeagueHeaderPill(
            icon: Icons.local_fire_department_rounded,
            color: c.primary,
            value: s.streakShort(
              state.streakCount,
              isWeekly: state.isWeeklyStreak,
            ),
          ),
          const SizedBox(width: 8),
          _LeagueHeaderPill(
            icon: Icons.bolt_rounded,
            color: c.warning,
            value: '${state.weeklyXp} XP',
          ),
          const SizedBox(width: 16),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: Column(
        children: [
          // Карточка прогресса дивизионов
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: context.isDarkTheme
                        ? const Color(0xFF090B0E)
                        : const Color(0xFFD5DCE6),
                    offset: const Offset(0, 2.5),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Column(
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < allDivisions.length; i++) ...[
                          _DivisionStep(
                            division: allDivisions[i],
                            isCompleted: i < currentIndex,
                            isCurrent: i == currentIndex,
                            isNext: i == currentIndex + 1,
                          ),
                          if (i < allDivisions.length - 1)
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 4,
                                right: 4,
                                bottom: 32,
                              ),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: i < currentIndex
                                    ? c.success
                                    : c.textMuted,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ladderProgress,
                      minHeight: 5,
                      backgroundColor: c.surfaceElevated,
                      valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          division.next != null
                              ? s.t(
                                  '${division.localizedShortTitle(s)} · Топ-${LeagueDivision.promotionCount} → ${division.next!.localizedShortTitle(s)}',
                                  '${division.localizedShortTitle(s)} · Top ${LeagueDivision.promotionCount} → ${division.next!.localizedShortTitle(s)}',
                                )
                              : s.t(
                                  '${division.localizedTitle(s)} · Высший дивизион',
                                  '${division.localizedTitle(s)} · Top division',
                                ),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: c.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        timeLeft,
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Список лидеров или приглашение войти в лигу
          Expanded(
            child: Builder(
              builder: (context) {
                final storeConfig = ref.watch(storeConfigProvider);
                final authService = ref.watch(authServiceProvider);
                final authAsync = ref.watch(authUserStreamProvider);
                final currentUser =
                    authAsync.valueOrNull ?? authService.currentUser;
                if (currentUser == null) {
                  final isDark = context.isDarkTheme;
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      child: Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDark
                                ? [
                                    c.surfaceElevated.withValues(alpha: 0.92),
                                    c.surface.withValues(alpha: 0.96),
                                  ]
                                : [
                                    c.surface,
                                    c.surfaceElevated.withValues(alpha: 0.7),
                                  ],
                          ),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.10)
                                : c.border,
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: c.primary.withValues(
                                alpha: isDark ? 0.08 : 0.05,
                              ),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                            BoxShadow(
                              color: isDark
                                  ? const Color(0xFF090B0E)
                                  : const Color(0xFFD5DCE6),
                              offset: const Offset(0, 2.5),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    c.primary.withValues(alpha: 0.22),
                                    c.primary.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                              child: Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: c.primary.withValues(alpha: 0.14),
                                  border: Border.all(
                                    color: c.primary.withValues(alpha: 0.45),
                                    width: 1.2,
                                  ),
                                ),
                                child: Icon(
                                  Icons.emoji_events_rounded,
                                  color: c.primary,
                                  size: 28,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              s.t(
                                'Участвуйте в еженедельной лиге',
                                'Join the Weekly League',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 17.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              storeConfig.isGooglePlay
                                  ? s.t(
                                      'Войдите через Google, чтобы копить XP недели, соревноваться с другими атлетами и подниматься в Алмазную лигу.',
                                      'Sign in with Google to earn weekly XP, compete with other athletes, and climb to Diamond League.',
                                    )
                                  : s.t(
                                      'Создайте гостевой профиль, чтобы копить XP недели, соревноваться с другими атлетами и подниматься в Алмазную лигу.',
                                      'Start a guest profile to earn weekly XP, compete with other athletes, and climb to Diamond League.',
                                    ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (storeConfig.isGooglePlay)
                              Tactile3DButton(
                                onPressed: _signingIn ? null : _signInWithGoogle,
                                isLoading: _signingIn,
                                color: c.primary,
                                icon: Icons.login_rounded,
                                label: s.t(
                                  'Войти через Google',
                                  'Sign in with Google',
                                ),
                              )
                            else
                              Tactile3DButton(
                                onPressed: _signingIn
                                    ? null
                                    : () async {
                                        setState(() => _signingIn = true);
                                        try {
                                          await ref
                                              .read(authServiceProvider)
                                              .ensureGuestProfile();
                                        } finally {
                                          if (mounted) {
                                            setState(() => _signingIn = false);
                                          }
                                        }
                                      },
                                isLoading: _signingIn,
                                color: c.primary,
                                icon: Icons.person_outline_rounded,
                                label: s.t(
                                  'Продолжить как гость',
                                  'Continue as guest',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return StreamBuilder<QuerySnapshot>(
                  stream: _streamForDivision(state.leagueDivision),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      final error = snapshot.error ?? 'Unknown leaderboard error';
                      if (_lastReportedError != error) {
                        _lastReportedError = error;
                        ErrorReporter.record(
                          error,
                          snapshot.stackTrace,
                          reason: 'LeagueScreen.leaderboardStream',
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.cloud_off_rounded,
                              size: 48,
                              color: c.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              s.t(
                                'Не удалось загрузить лигу.\nПроверьте подключение к интернету.',
                                'Failed to load leaderboard.\nCheck your internet connection.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    _lastReportedError = null;

                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: c.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: c.border),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 58,
                                  height: 58,
                                  decoration: BoxDecoration(
                                    color: division.color.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: division.color.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.emoji_events_rounded,
                                    size: 28,
                                    color: division.color,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  s.t(
                                    'Сезон дивизиона открыт',
                                    'Division season is open',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  s.t(
                                    'В ${division.localizedTitle(s)} пока нет участников на этой неделе.\nЗавершите тренировку сегодня и возглавьте таблицу!',
                                    'No contenders in ${division.localizedTitle(s)} yet this week.\nFinish a workout today to claim #1!',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: c.textSecondary,
                                    fontSize: 13.5,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    final users = snapshot.data!.docs;
                    final isColdStartRoom = users.length < 5;

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: users.length + (isColdStartRoom ? 1 : 0),
                      itemBuilder: (context, rawIndex) {
                        if (isColdStartRoom && rawIndex == 0) {
                          return _ColdStartDivisionBanner(
                            division: division,
                            participantCount: users.length,
                          );
                        }
                        final index = isColdStartRoom ? rawIndex - 1 : rawIndex;
                        final data =
                            users[index].data() as Map<String, dynamic>;
                        final isMe = users[index].id == currentUser.uid;
                        final zone = division.zoneForRank(index, users.length);

                        final name =
                            (data['user_name'] as String? ??
                            s.t('Атлет', 'Athlete'));
                        final xp = (data['weekly_xp'] as num?)?.toInt() ?? 0;

                        final isPromotion = zone == LeagueZone.promotion;
                        final isDemotion = zone == LeagueZone.demotion;
                        final isDark =
                            Theme.of(context).brightness == Brightness.dark;
                        final podiumColor = _podiumAccentForRank(
                          index,
                          isDark: isDark,
                        );

                        final rankColor = podiumColor ??
                            (isMe
                                ? c.primary
                                : (isPromotion
                                      ? c.success
                                      : (isDemotion
                                            ? c.danger
                                            : c.textSecondary)));

                        final borderColor = isMe
                            ? c.primary
                            : (podiumColor != null
                                  ? podiumColor.withValues(alpha: 0.45)
                                  : (isPromotion
                                        ? c.success.withValues(alpha: 0.4)
                                        : (isDemotion
                                              ? c.danger.withValues(alpha: 0.35)
                                              : c.border)));

                        return Column(
                          children: [
                            if (index == 0 && division.next != null)
                              _ZoneBanner(
                                text: s.t(
                                  'Зона повышения (Топ-${LeagueDivision.promotionCount})',
                                  'Promotion Zone (Top ${LeagueDivision.promotionCount})',
                                ),
                                icon: Icons.arrow_drop_up_rounded,
                                color: c.success,
                              ),
                            if (division.previous != null &&
                                users.length >= 10 &&
                                index ==
                                    users.length - LeagueDivision.demotionCount)
                              _ZoneBanner(
                                text: s.t('Зона вылета', 'Demotion Zone'),
                                icon: Icons.arrow_drop_down_rounded,
                                color: c.danger,
                              ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? c.primary.withValues(alpha: 0.09)
                                      : (podiumColor != null
                                            ? podiumColor.withValues(
                                                alpha: 0.05,
                                              )
                                            : c.surface),
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: borderColor,
                                    width: isMe ? 1.4 : 1,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: IntrinsicHeight(
                                    child: Row(
                                      children: [
                                        if (isPromotion)
                                          Container(
                                            width: 3.5,
                                            color: c.success,
                                          )
                                        else if (isDemotion)
                                          Container(
                                            width: 3.5,
                                            color: c.danger,
                                          ),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 13,
                                              vertical: 11,
                                            ),
                                            child: Row(
                                              children: [
                                                _RankBadge(
                                                  rank: index + 1,
                                                  podiumColor: podiumColor,
                                                  fallbackColor: rankColor,
                                                ),
                                                const SizedBox(width: 10),
                                                Container(
                                                  width: 34,
                                                  height: 34,
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    color: isMe
                                                        ? c.primary
                                                        : (podiumColor != null
                                                              ? podiumColor
                                                                    .withValues(
                                                                      alpha:
                                                                          0.16,
                                                                    )
                                                              : c.surfaceElevated),
                                                    shape: BoxShape.circle,
                                                    border: podiumColor != null
                                                        ? Border.all(
                                                            color: podiumColor
                                                                .withValues(
                                                                  alpha: 0.45,
                                                                ),
                                                          )
                                                        : null,
                                                  ),
                                                  child: Text(
                                                    _initials(name),
                                                    style: TextStyle(
                                                      color: isMe
                                                          ? Colors.white
                                                          : (podiumColor ??
                                                                c.textPrimary),
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Text(
                                                    isMe
                                                        ? s.t(
                                                            '$name (вы)',
                                                            '$name (You)',
                                                          )
                                                        : name,
                                                    style: TextStyle(
                                                      color: c.textPrimary,
                                                      fontWeight: isMe ||
                                                              podiumColor !=
                                                                  null
                                                          ? FontWeight.w700
                                                          : FontWeight.w500,
                                                      fontSize: 15,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  '$xp XP',
                                                  style: TextStyle(
                                                    color: isMe
                                                        ? c.primary
                                                        : (podiumColor ??
                                                              (isPromotion
                                                                    ? c.success
                                                                    : c.textSecondary)),
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

Color? _podiumAccentForRank(int index, {bool isDark = true}) {
  switch (index) {
    case 0:
      return isDark ? const Color(0xFFF5B731) : const Color(0xFFB45309); // Золото
    case 1:
      return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569); // Серебро
    case 2:
      return isDark ? const Color(0xFFD97736) : const Color(0xFF9A3412); // Бронза
    default:
      return null;
  }
}

class _LeagueHeaderPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;

  const _LeagueHeaderPill({
    required this.icon,
    required this.color,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  final int rank;
  final Color? podiumColor;
  final Color fallbackColor;

  const _RankBadge({
    required this.rank,
    required this.podiumColor,
    required this.fallbackColor,
  });

  @override
  Widget build(BuildContext context) {
    if (podiumColor != null) {
      return Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: podiumColor!.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: podiumColor!.withValues(alpha: 0.45)),
        ),
        child: Text(
          '$rank',
          style: TextStyle(
            color: podiumColor,
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
          ),
        ),
      );
    }
    return SizedBox(
      width: 28,
      child: Text(
        '$rank',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: fallbackColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
      ),
    );
  }
}

class _DivisionStep extends StatelessWidget {
  final LeagueDivision division;
  final bool isCompleted;
  final bool isCurrent;
  final bool isNext;

  const _DivisionStep({
    required this.division,
    required this.isCompleted,
    required this.isCurrent,
    required this.isNext,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    final badgeColor = isCurrent
        ? division.color
        : (isCompleted ? division.color.withValues(alpha: 0.8) : c.textMuted);

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 64),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCurrent)
            Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: c.primary,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                s.t('ВЫ', 'YOU'),
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            )
          else
            const SizedBox(height: 19),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: isCurrent ? 42 : 36,
                height: isCurrent ? 42 : 36,
                decoration: BoxDecoration(
                  color: isCurrent
                      ? division.color.withValues(alpha: 0.16)
                      : c.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isCurrent ? c.primary : c.border,
                    width: isCurrent ? 1.5 : 1,
                  ),
                ),
                child: Icon(
                  Icons.shield_rounded,
                  size: isCurrent ? 21 : 18,
                  color: badgeColor,
                ),
              ),
              if (isCompleted)
                Positioned(
                  right: -3,
                  bottom: -3,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: c.success,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 9,
                      color: Colors.white,
                    ),
                  ),
                )
              else if (!isCurrent)
                Positioned(
                  right: -3,
                  bottom: -3,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.border),
                    ),
                    child: Icon(Icons.lock_rounded, size: 8, color: c.textMuted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            division.localizedShortTitle(s),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: isCurrent ? c.textPrimary : c.textSecondary,
              fontSize: 11,
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isCurrent
                ? s.t('Здесь', 'Here')
                : (isCompleted
                      ? s.t('Пройдена', 'Done')
                      : (isNext ? s.t('Далее', 'Next') : s.t('Цель', 'Goal'))),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: isCurrent ? c.primary : c.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ColdStartDivisionBanner extends StatelessWidget {
  final LeagueDivision division;
  final int participantCount;

  const _ColdStartDivisionBanner({
    required this.division,
    required this.participantCount,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: division.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: division.color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: division.color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s.t(
                'Сезон открыт ($participantCount в комнате). Набирайте XP, чтобы закрепиться в топ-${LeagueDivision.promotionCount} до конца недели!',
                'Season open ($participantCount in room). Earn XP to lock in Top ${LeagueDivision.promotionCount} before week end!',
              ),
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoneBanner extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;

  const _ZoneBanner({
    required this.text,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(child: Divider(color: color.withValues(alpha: 0.3))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 2),
                  Text(
                    text,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: Divider(color: color.withValues(alpha: 0.3))),
        ],
      ),
    );
  }
}