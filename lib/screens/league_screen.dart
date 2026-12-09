import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/league_division.dart';
import '../providers/streak_provider.dart';
import '../theme/app_theme.dart';

class LeagueScreen extends ConsumerWidget {
  final Color primaryColor;
  final Color secondaryColor;

  const LeagueScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
  });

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final currentUser = FirebaseAuth.instance.currentUser;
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
                s.streakShort(state.streakCount, isWeekly: state.isWeeklyStreak),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 14,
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
                  fontSize: 14,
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
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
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
                            padding: const EdgeInsets.only(bottom: 26),
                            child: Icon(
                              Icons.arrow_forward_rounded,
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
                                  '${division.title} · Топ-${LeagueDivision.promotionCount} → ${division.next!.title}',
                                  '${division.localizedTitle(s)} · Top ${LeagueDivision.promotionCount} → ${division.next!.localizedTitle(s)}',
                                )
                              : s.t(
                                  '${division.title} · Высший дивизион',
                                  '${division.localizedTitle(s)} · Top division',
                                ),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12,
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

          // Список лидеров
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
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
                      child: Text(
                        s.t(
                          'Пока нет участников.\nНачните тренироваться и станьте первым!',
                          'No participants yet.\nStart training to take the first spot!',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textSecondary, fontSize: 14),
                      ),
                    ),
                  );
                }

                final users = snapshot.data!.docs;

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final data = users[index].data() as Map<String, dynamic>;
                    final isMe =
                        currentUser != null &&
                        users[index].id == currentUser.uid;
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
                                    color: isMe ? c.primary : c.surfaceElevated,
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
                                    color: isMe ? c.primary : c.textSecondary,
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
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: c.primary,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              s.t('ТЕКУЩАЯ', 'CURRENT'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          )
        else
          const SizedBox(height: 18),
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
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: isCurrent ? c.primary : c.border,
                  width: isCurrent ? 1.5 : 1,
                ),
              ),
              child: Icon(
                Icons.shield_rounded,
                size: isCurrent ? 22 : 18,
                color: badgeColor,
              ),
            ),
            if (isCompleted)
              Positioned(
                right: -3,
                bottom: -3,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    color: c.success,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 10,
                    color: Colors.white,
                  ),
                ),
              )
            else if (!isCurrent)
              Positioned(
                right: -3,
                bottom: -3,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    color: c.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.border),
                  ),
                  child: Icon(Icons.lock_rounded, size: 9, color: c.textMuted),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          division.localizedShortTitle(s),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: isCurrent ? c.textPrimary : c.textSecondary,
            fontSize: 11,
            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        Text(
          isCurrent
              ? s.t('Вы здесь', 'You')
              : (isCompleted
                    ? s.t('Пройдена', 'Done')
                    : (isNext ? s.t('Далее', 'Next') : s.t('Цель', 'Goal'))),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: isCurrent ? c.primary : c.textMuted,
            fontSize: 9,
            fontWeight: FontWeight.w600,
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
