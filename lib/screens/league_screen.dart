import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/league_division.dart';
import '../providers/streak_provider.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_companion.dart';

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
  late final Stream<User?> _userStream;
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    _userStream = Firebase.apps.isNotEmpty
        ? AuthService().userStream
        : Stream<User?>.value(null);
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
    setState(() => _signingIn = true);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final creds = await AuthService().signInWithGoogle();
      if (!mounted) return;
      if (creds == null) {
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
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                color: c.primary,
                size: 18,
              ),
              const SizedBox(width: 4),
              Text(
                s.streakShort(
                  state.streakCount,
                  isWeekly: state.isWeeklyStreak,
                ),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.bolt_rounded, color: c.warning, size: 18),
              const SizedBox(width: 2),
              Text(
                '${state.weeklyXp} XP',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 16),
            ],
          ),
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
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < allDivisions.length; i++) ...[
                        Expanded(
                          child: _DivisionStep(
                            division: allDivisions[i],
                            isCompleted: i < currentIndex,
                            isCurrent: i == currentIndex,
                            isNext: i == currentIndex + 1,
                          ),
                        ),
                        if (i < allDivisions.length - 1)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 14,
                              color: i < currentIndex ? c.success : c.textMuted,
                            ),
                          ),
                      ],
                    ],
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

          // Список лидеров или приглашение войти через Google
          Expanded(
            child: StreamBuilder<User?>(
              stream: _userStream,
              initialData: Firebase.apps.isNotEmpty
                  ? FirebaseAuth.instance.currentUser
                  : null,
              builder: (context, authSnap) {
                final currentUser = authSnap.data;
                if (currentUser == null) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      child: AppCard(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MascotCompanion(
                              pose: 'bear_league',
                              size: 108,
                              fallback: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: c.primary.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: c.primary.withValues(alpha: 0.4),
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
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              s.t(
                                'Войдите через Google, чтобы копить XP недели, соревноваться с другими атлетами и подниматься в Алмазную лигу.',
                                'Sign in with Google to earn weekly XP, compete with other athletes, and climb to Diamond League.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: _signingIn ? null : _signInWithGoogle,
                                icon: _signingIn
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.login_rounded, size: 20),
                                label: Text(
                                  s.t(
                                    'Войти через Google',
                                    'Sign in with Google',
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('leaderboard')
                      .orderBy('weekly_xp', descending: true)
                      .limit(30)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      debugPrint('League stream error: ${snapshot.error}');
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

                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MascotCompanion(
                                pose: 'bear_league',
                                size: 112,
                                fallback: Icon(
                                  Icons.emoji_events_outlined,
                                  size: 46,
                                  color: c.textMuted,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                s.t(
                                  'Пока нет участников.\nНачните тренироваться и станьте первым!',
                                  'No participants yet.\nStart training to take the first spot!',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: c.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final users = snapshot.data!.docs;

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: users.length,
                      itemBuilder: (context, index) {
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

                        final rankColor = isMe
                            ? c.primary
                            : (isPromotion
                                  ? c.success
                                  : (isDemotion ? c.danger : c.textSecondary));

                        final borderColor = isMe
                            ? c.primary
                            : (isPromotion
                                  ? c.success.withValues(alpha: 0.35)
                                  : (isDemotion
                                        ? c.danger.withValues(alpha: 0.35)
                                        : c.border));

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
                              child: AppCard(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                borderColor: borderColor,
                                backgroundColor: isMe
                                    ? c.primary.withValues(alpha: 0.08)
                                    : c.surface,
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 26,
                                      child: Text(
                                        '${index + 1}',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: rankColor,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: isMe
                                            ? c.primary
                                            : c.surfaceElevated,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                        _initials(name),
                                        style: TextStyle(
                                          color: isMe
                                              ? Colors.white
                                              : c.textPrimary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        isMe
                                            ? s.t('$name (вы)', '$name (You)')
                                            : name,
                                        style: TextStyle(
                                          color: c.textPrimary,
                                          fontWeight: isMe
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          fontSize: 15,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '$xp XP',
                                      style: TextStyle(
                                        color: isMe
                                            ? c.primary
                                            : c.textSecondary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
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
        : (isCompleted ? division.color.withValues(alpha: 0.75) : c.textMuted);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isCurrent)
          Container(
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: c.primary,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              s.t('ВЫ', 'YOU'),
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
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
              width: isCurrent ? 40 : 34,
              height: isCurrent ? 40 : 34,
              decoration: BoxDecoration(
                color: isCurrent
                    ? division.color.withValues(alpha: 0.16)
                    : c.surfaceElevated,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: isCurrent ? c.primary : c.border,
                  width: isCurrent ? 1.5 : 1,
                ),
              ),
              child: Icon(
                Icons.shield_rounded,
                size: isCurrent ? 20 : 17,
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
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            division.localizedShortTitle(s),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: isCurrent ? c.textPrimary : c.textSecondary,
              fontSize: 11,
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            isCurrent
                ? s.t('Здесь', 'Here')
                : (isCompleted
                      ? s.t('Пройдена', 'Done')
                      : (isNext ? s.t('Далее', 'Next') : s.t('Цель', 'Goal'))),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: isCurrent ? c.primary : c.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: color),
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
          Expanded(child: Divider(color: color.withValues(alpha: 0.3))),
        ],
      ),
    );
  }
}