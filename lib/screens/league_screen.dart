import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../logic/league_engine.dart';
import '../logic/streak_society_logic.dart' as streak_society_logic;
import '../models/league_division.dart';
import '../providers/auth_provider.dart';
import '../providers/streak_provider.dart';
import '../services/avatar_service.dart';
import '../services/error_reporter.dart';
import '../services/league_data_source.dart';
import '../services/ugc_moderation_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cosmetic_backgrounds.dart';
import '../widgets/crystal_shop_pill.dart';
import '../widgets/league_podium.dart';
import '../widgets/league_results_sheet.dart';
import '../widgets/tactile_button.dart';
import '../widgets/ugc_moderation_sheet.dart';
import '../widgets/user_avatar.dart';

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
  Stream<List<LeagueMember>>? _leaderboardStream;
  String? _cachedDivision;
  String? _cachedSeasonWeek;
  int _retryToken = 0;
  Object? _lastReportedError;
  bool _signingIn = false;
  bool _showPodium = true;
  String? _attemptedSettleWeek;

  Stream<List<LeagueMember>> _streamFor(
    LeagueDataSource dataSource,
    String division,
    String seasonWeek,
  ) {
    if (_leaderboardStream == null ||
        _cachedDivision != division ||
        _cachedSeasonWeek != seasonWeek) {
      _cachedDivision = division;
      _cachedSeasonWeek = seasonWeek;
      _lastReportedError = null;
      _leaderboardStream = dataSource
          .watchDivision(
            division: division,
            seasonWeek: seasonWeek,
          )
          .map((members) {
            if (mounted) {
              final uid = ref.read(authUserStreamProvider).valueOrNull?.uid ??
                  ref.read(authServiceProvider).currentUser?.uid;
              ref.read(lastLeagueRoomProvider.notifier).state = (
                division: division,
                seasonWeek: seasonWeek,
                userUid: uid,
                members: members,
              );
            }
            return members;
          });
    }
    return _leaderboardStream!;
  }

  void _retryLeaderboard() {
    setState(() {
      _retryToken++;
      _leaderboardStream = null;
      _lastReportedError = null;
    });
  }

  void _maybeSettlePendingSeason({
    required String? pendingWeek,
    required String? pendingDivision,
    required String userUid,
    required bool useCloudFunctions,
    required LeagueDataSource dataSource,
  }) {
    if (useCloudFunctions ||
        pendingWeek == null ||
        pendingWeek.isEmpty ||
        _attemptedSettleWeek == pendingWeek) {
      return;
    }
    _attemptedSettleWeek = pendingWeek;
    final divId = pendingDivision ?? ref.read(streakProvider).leagueDivision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(() async {
        final finishedMembers = await dataSource.fetchDivision(
          division: divId,
          seasonWeek: pendingWeek,
        );
        if (!mounted) return;
        await ref.read(streakProvider.notifier).settlePendingLeagueSeason(
              finishedSeasonMembers: finishedMembers,
              userUid: userUid,
              useCloudFunctions: useCloudFunctions,
            );
      }());
    });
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

  Future<void> _openModerationSheet(
    LeagueMember member, {
    required String divisionId,
    required String seasonWeek,
  }) async {
    if (member.isMe) return;
    await showUgcModerationSheet(
      context: context,
      ref: ref,
      member: member,
      divisionId: divisionId,
      seasonWeek: seasonWeek,
    );
  }

  Future<void> _openResultsSheet(LeagueSeasonSummary summary) async {
    await showLeagueResultsSheet(
      context: context,
      summary: summary,
      onDismiss: () =>
          ref.read(streakProvider.notifier).markLeagueSummarySeen(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final state = ref.watch(streakProvider);
    final storeConfig = ref.watch(storeConfigProvider);
    final dataSource = ref.watch(leagueDataSourceProvider);
    final authService = ref.watch(authServiceProvider);
    final authAsync = ref.watch(authUserStreamProvider);
    final currentUser = authAsync.valueOrNull ?? authService.currentUser;
    final moderation = currentUser != null
        ? ref.watch(ugcModerationProvider)
        : const UgcModerationState();

    final nowUtc = clock.now().toUtc();
    final seasonWeek = state.seasonWeek.isNotEmpty
        ? state.seasonWeek
        : utcSeasonWeekKey(nowUtc);
    final division = LeagueDivision.fromId(state.leagueDivision);
    final allDivisions = _orderedDivisions(division);
    final currentIndex = allDivisions
        .indexOf(division)
        .clamp(0, allDivisions.length - 1);
    final ladderProgress = allDivisions.length <= 1
        ? 1.0
        : (currentIndex + 1) / allDivisions.length;
    final timeLeft = LeagueDivision.formatCountdown(
      LeagueDivision.timeUntilWeekEnd(nowUtc),
      isEn: s.isEn,
    );

    final isSocietyActive = streak_society_logic.isStreakSocietyActive(
      state,
      now: clock.now(),
    );
    final streakFlameColor = isSocietyActive
        ? (isDark ? const Color(0xFFF5B731) : const Color(0xFFB45309))
        : c.primary;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        titleSpacing: 12,
        title: Text(
          s.tabLeague,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          _LeagueHeaderPill(
            key: isSocietyActive
                ? const Key('league_streak_society_gold_flame')
                : null,
            icon: Icons.local_fire_department_rounded,
            color: streakFlameColor,
            value: s.streakShort(
              state.streakCount,
              isWeekly: state.isWeeklyStreak,
            ),
          ),
          const SizedBox(width: 4),
          _LeagueHeaderPill(
            icon: Icons.bolt_rounded,
            color: c.warning,
            value: '${state.weeklyXp} XP',
          ),
          const SizedBox(width: 4),
          const Center(child: CrystalShopPill(compact: true)),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: Column(
        children: [
          // Карточка прогресса дивизионов со щитами SVG
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border, width: 1),
                boxShadow: [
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
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ladderProgress,
                      minHeight: 5,
                      backgroundColor: c.surfaceElevated,
                      valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                    ),
                  ),
                  const SizedBox(height: 10),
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

          // Баннер итогов завершённой недели (если не просмотрен)
          if (state.hasUnreadLeagueSummary && state.lastLeagueSummary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _WeeklyResultsBanner(
                summary: state.lastLeagueSummary!,
                onTap: () => _openResultsSheet(state.lastLeagueSummary!),
              ),
            ),

          // Список лидеров или приглашение войти в лигу
          Expanded(
            child: Builder(
              builder: (context) {
                if (currentUser == null) {
                  return _SignedOutLeagueCard(
                    isGooglePlay: storeConfig.isGooglePlay,
                    signingIn: _signingIn,
                    onGoogleSignIn: _signInWithGoogle,
                    onGuestSignIn: () async {
                      setState(() => _signingIn = true);
                      try {
                        await ref
                            .read(authServiceProvider)
                            .ensureGuestProfile();
                      } finally {
                        if (mounted) setState(() => _signingIn = false);
                      }
                    },
                  );
                }

                return StreamBuilder<List<LeagueMember>>(
                  key: ValueKey('lb_${division.id}_${seasonWeek}_$_retryToken'),
                  stream: _streamFor(dataSource, division.id, seasonWeek),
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
                      final errorCode = _leagueErrorCode(error);
                      final isServerError = errorCode == 'failed-precondition' ||
                          errorCode == 'permission-denied' ||
                          errorCode == 'unauthenticated';
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isServerError
                                    ? Icons.sync_problem_rounded
                                    : Icons.cloud_off_rounded,
                                size: 48,
                                color: c.textMuted,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _leagueErrorText(error, s),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: c.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                              if (errorCode != null && errorCode.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  s.t('Код: $errorCode', 'Code: $errorCode'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: c.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
                              SizedBox(
                                width: 200,
                                child: Tactile3DButton(
                                  onPressed: _retryLeaderboard,
                                  color: c.primary,
                                  icon: Icons.refresh_rounded,
                                  label: s.t('Повторить', 'Retry'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    _lastReportedError = null;

                    _maybeSettlePendingSeason(
                      pendingWeek: state.pendingLeagueWeek,
                      pendingDivision: state.pendingLeagueDivision,
                      userUid: currentUser.uid,
                      useCloudFunctions: storeConfig.enableCloudFunctions,
                      dataSource: dataSource,
                    );

                    final realMembers = snapshot.data ?? const <LeagueMember>[];
                    final myAvatar = ref.watch(userAvatarProvider);
                    final me = LeagueMember(
                      uid: currentUser.uid,
                      userName: state.userName.trim().isEmpty
                          ? s.t('Атлет', 'Athlete')
                          : state.userName,
                      weeklyXp: state.weeklyXp,
                      avatarIndex: state.avatarIndex,
                      avatarB64: myAvatar?.hasPhoto == true
                          ? myAvatar!.base64
                          : null,
                      avatarMime: myAvatar?.hasPhoto == true
                          ? myAvatar!.mime
                          : null,
                      avatarUpdatedAt: myAvatar?.updatedAt,
                      equippedFrameId: state.equippedFrameId,
                      equippedBadgeId: state.equippedBadgeId,
                      isMe: true,
                    );

                    final room = buildHybridRoom(
                      division: division.id,
                      seasonWeek: seasonWeek,
                      realMembers: realMembers,
                      currentUser: me,
                      nowUtc: nowUtc,
                    );

                    final podiumMembers =
                        _showPodium ? room.take(3).toList() : const <LeagueMember>[];
                    final listStartIndex = _showPodium ? podiumMembers.length : 0;

                    return Column(
                      children: [
                        // Панель переключения олимпийского подиума и размера комнаты
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  s.t(
                                    'Участников: ${room.length}/$leagueRoomSize',
                                    'Players: ${room.length}/$leagueRoomSize',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Semantics(
                                button: true,
                                label: _showPodium
                                    ? s.t('Скрыть подиум', 'Hide podium')
                                    : s.t('Показать подиум', 'Show podium'),
                                child: TextButton.icon(
                                  key: const Key('league_podium_toggle'),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                  ),
                                  onPressed: () {
                                    setState(() => _showPodium = !_showPodium);
                                  },
                                  icon: Icon(
                                    _showPodium
                                        ? Icons.view_list_rounded
                                        : Icons.emoji_events_outlined,
                                    size: 18,
                                    color: c.primary,
                                  ),
                                  label: Text(
                                    _showPodium
                                        ? s.t('Таблица', 'Table')
                                        : s.t('Подиум', 'Podium'),
                                    style: TextStyle(
                                      color: c.primary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                            itemCount:
                                (room.length - listStartIndex) + (_showPodium ? 1 : 0),
                            itemBuilder: (context, rawIndex) {
                              if (_showPodium && rawIndex == 0) {
                                return Column(
                                  children: [
                                    if (division.next != null)
                                      _ZoneBanner(
                                        text: s.t(
                                          'Зона повышения (Топ-${LeagueDivision.promotionCount})',
                                          'Promotion Zone (Top ${LeagueDivision.promotionCount})',
                                        ),
                                        icon: Icons.arrow_drop_up_rounded,
                                        color: c.success,
                                      ),
                                    LeagueOlympicPodium(
                                      topThree: podiumMembers,
                                      hiddenPhotoUids:
                                          moderation.hiddenPhotoUids,
                                      hiddenNameUids: moderation.hiddenNameUids,
                                      onMemberTap: (m) => _openModerationSheet(
                                        m,
                                        divisionId: division.id,
                                        seasonWeek: seasonWeek,
                                      ),
                                    ),
                                  ],
                                );
                              }

                              final index = _showPodium
                                  ? listStartIndex + (rawIndex - 1)
                                  : rawIndex;
                              final member = room[index];
                              final zone =
                                  division.zoneForRank(index, room.length);
                              final isPromotion = zone == LeagueZone.promotion;
                              final isDemotion = zone == LeagueZone.demotion;
                              final podiumColor =
                                  _podiumAccentForRank(index, isDark: isDark);

                              final displayName =
                                  moderation.isNameHidden(member.uid) &&
                                          !member.isMe
                                      ? s.t('Участник', 'Participant')
                                      : member.userName;
                              final photoHidden =
                                  moderation.isPhotoHidden(member.uid) &&
                                      !member.isMe;

                              final rankColor = podiumColor ??
                                  (member.isMe
                                      ? c.primary
                                      : (isPromotion
                                          ? c.success
                                          : (isDemotion
                                              ? c.danger
                                              : c.textSecondary)));

                              final borderColor = member.isMe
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
                                  if (!_showPodium &&
                                      index == 0 &&
                                      division.next != null)
                                    _ZoneBanner(
                                      text: s.t(
                                        'Зона повышения (Топ-${LeagueDivision.promotionCount})',
                                        'Promotion Zone (Top ${LeagueDivision.promotionCount})',
                                      ),
                                      icon: Icons.arrow_drop_up_rounded,
                                      color: c.success,
                                    ),
                                  if (division.previous != null &&
                                      room.length >= 10 &&
                                      index ==
                                          room.length -
                                              LeagueDivision.demotionCount)
                                    _ZoneBanner(
                                      text: s.t('Зона вылета', 'Demotion Zone'),
                                      icon: Icons.arrow_drop_down_rounded,
                                      color: c.danger,
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Material(
                                      color: member.isMe
                                          ? c.primary.withValues(alpha: 0.09)
                                          : (podiumColor != null
                                              ? podiumColor.withValues(
                                                  alpha: 0.05,
                                                )
                                              : c.surface),
                                      borderRadius: BorderRadius.circular(15),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(15),
                                        onTap: member.isMe
                                            ? null
                                            : () => _openModerationSheet(
                                                  member,
                                                  divisionId: division.id,
                                                  seasonWeek: seasonWeek,
                                                ),
                                        child: Container(
                                          constraints: const BoxConstraints(
                                            minHeight: 54,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(15),
                                            border: Border.all(
                                              color: borderColor,
                                              width: member.isMe ? 1.4 : 1,
                                            ),
                                          ),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(14),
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
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 13,
                                                        vertical: 10,
                                                      ),
                                                      child: Row(
                                                        children: [
                                                          _RankBadge(
                                                            rank: index + 1,
                                                            podiumColor:
                                                                podiumColor,
                                                            fallbackColor:
                                                                rankColor,
                                                          ),
                                                          const SizedBox(
                                                            width: 10,
                                                          ),
                                                          SizedBox(
                                                            width: 40,
                                                            height: 40,
                                                            child: Center(
                                                              child: UserAvatar(
                                                                uid: member.uid,
                                                                displayName:
                                                                    displayName,
                                                                avatarIndex: member
                                                                    .avatarIndex,
                                                                avatarB64: member
                                                                    .avatarB64,
                                                                avatarMime: member
                                                                    .avatarMime,
                                                                avatarUpdatedAt:
                                                                    member
                                                                        .avatarUpdatedAt,
                                                                isMe: member.isMe,
                                                                photoHidden:
                                                                    photoHidden,
                                                                accentColor:
                                                                    podiumColor,
                                                                borderWidth: 1.4,
                                                                size: 34,
                                                                frameId: member
                                                                    .equippedFrameId,
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 10,
                                                          ),
                                                          Expanded(
                                                            child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Text(
                                                                  member.isMe
                                                                      ? s.t(
                                                                          '$displayName (вы)',
                                                                          '$displayName (You)',
                                                                        )
                                                                      : displayName,
                                                                  style: TextStyle(
                                                                    color: c
                                                                        .textPrimary,
                                                                    fontWeight: member
                                                                                .isMe ||
                                                                            podiumColor !=
                                                                                null
                                                                        ? FontWeight
                                                                            .w700
                                                                        : FontWeight
                                                                            .w500,
                                                                    fontSize:
                                                                        15,
                                                                  ),
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                ),
                                                                if (CosmeticTitleBadgePill.resolve(
                                                                      member
                                                                          .equippedBadgeId,
                                                                    ) !=
                                                                    null) ...[
                                                                  const SizedBox(
                                                                    height: 3,
                                                                  ),
                                                                  CosmeticTitleBadgePill(
                                                                    badgeId: member
                                                                        .equippedBadgeId,
                                                                    compact:
                                                                        true,
                                                                  ),
                                                                ],
                                                              ],
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          Text(
                                                            '${member.weeklyXp} XP',
                                                            style: TextStyle(
                                                              color: member.isMe
                                                                  ? c.primary
                                                                  : (podiumColor ??
                                                                      (isPromotion
                                                                          ? c.success
                                                                          : c.textSecondary)),
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              fontSize: 14,
                                                              fontFeatures: const [
                                                                FontFeature
                                                                    .tabularFigures(),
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
                                    ),
                                  ),
                                ],
                              );
                            },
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

String? _leagueErrorCode(Object error) {
  if (error is FirebaseException && error.code.isNotEmpty) {
    return error.code;
  }
  return null;
}

String _leagueErrorText(Object error, AppStrings s) {
  if (error is FirebaseException) {
    switch (error.code) {
      case 'failed-precondition':
        return s.t(
          'Лига обновляется на сервере.\nПопробуйте через пару минут.',
          'Leaderboard is updating on the server.\nPlease try again shortly.',
        );
      case 'permission-denied':
      case 'unauthenticated':
        return s.t(
          'Нет доступа к таблице лиги.\nПопробуйте перезайти в профиль или повторить позже.',
          'Cannot access the leaderboard.\nTry signing in again or retry later.',
        );
      default:
        break;
    }
  }
  return s.t(
    'Не удалось загрузить лигу.\nПроверьте подключение к интернету.',
    'Failed to load leaderboard.\nCheck your internet connection.',
  );
}

Color? _podiumAccentForRank(int index, {bool isDark = true}) {
  switch (index) {
    case 0:
      return LeagueDivision.gold.displayColor(isDark: isDark);
    case 1:
      return LeagueDivision.silver.displayColor(isDark: isDark);
    case 2:
      return LeagueDivision.bronze.displayColor(isDark: isDark);
    default:
      return null;
  }
}

class _WeeklyResultsBanner extends StatelessWidget {
  final LeagueSeasonSummary summary;
  final VoidCallback onTap;

  const _WeeklyResultsBanner({
    required this.summary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final accent = summary.isPromoted
        ? c.success
        : (summary.isDemoted ? c.warning : c.primary);
    final rewardSuffix =
        summary.rewardCrystals > 0 ? ' · +${summary.rewardCrystals}' : '';

    return Material(
      key: const Key('league_results_banner'),
      color: accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Icon(Icons.emoji_events_rounded, color: accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.t(
                    'Итоги недели: #${summary.rank}$rewardSuffix',
                    'Weekly results: #${summary.rank}$rewardSuffix',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (summary.rewardCrystals > 0) ...[
                Icon(
                  Icons.diamond_rounded,
                  size: 15,
                  color: context.isDarkTheme
                      ? AppColors.sky
                      : const Color(0xFF0369A1),
                ),
                const SizedBox(width: 4),
              ],
              Icon(Icons.chevron_right_rounded, color: accent, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignedOutLeagueCard extends StatelessWidget {
  final bool isGooglePlay;
  final bool signingIn;
  final VoidCallback onGoogleSignIn;
  final VoidCallback onGuestSignIn;

  const _SignedOutLeagueCard({
    required this.isGooglePlay,
    required this.signingIn,
    required this.onGoogleSignIn,
    required this.onGuestSignIn,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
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
              color: isDark ? Colors.white.withValues(alpha: 0.10) : c.border,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: c.primary.withValues(alpha: isDark ? 0.08 : 0.05),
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
                isGooglePlay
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
              if (isGooglePlay)
                Tactile3DButton(
                  onPressed: signingIn ? null : onGoogleSignIn,
                  isLoading: signingIn,
                  color: c.primary,
                  icon: Icons.login_rounded,
                  label: s.t('Войти через Google', 'Sign in with Google'),
                )
              else
                Tactile3DButton(
                  onPressed: signingIn ? null : onGuestSignIn,
                  isLoading: signingIn,
                  color: c.primary,
                  icon: Icons.person_outline_rounded,
                  label: s.t('Продолжить как гость', 'Continue as guest'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LeagueHeaderPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;

  const _LeagueHeaderPill({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12.5),
          const SizedBox(width: 3),
          Text(
            value,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 11.5,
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
    final isDark = context.isDarkTheme;
    final divColor = division.displayColor(isDark: isDark);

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
                width: isCurrent ? 44 : 38,
                height: isCurrent ? 44 : 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isCurrent
                      ? divColor.withValues(alpha: 0.16)
                      : c.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isCurrent ? c.primary : c.border,
                    width: isCurrent ? 1.5 : 1,
                  ),
                ),
                child: LeagueDivisionShield(
                  division: division,
                  size: isCurrent ? 30 : 24,
                  dimmed: !isCurrent && !isCompleted,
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
          Flexible(
            flex: 0,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width - 64,
              ),
              child: Padding(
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
                      Flexible(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: Divider(color: color.withValues(alpha: 0.3))),
        ],
      ),
    );
  }
}
