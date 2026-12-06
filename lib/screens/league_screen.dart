
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/league_division.dart';
import '../providers/streak_provider.dart';

class LeagueScreen extends ConsumerWidget {
  final Color primaryColor;
  final Color secondaryColor;

  const LeagueScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = FirebaseAuth.instance.currentUser;
    final state = ref.watch(streakProvider);
    final division = LeagueDivision.fromId(state.leagueDivision);
    final timeLeft = LeagueDivision.formatCountdown(
      LeagueDivision.timeUntilWeekEnd(DateTime.now()),
    );

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('🏆 Лига FitStreak'),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E1E1E),
      ),
      body: Column(
        children: [
          // ==================== ШАПКА ДИВИЗИОНА ====================
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  division.color.withValues(alpha: 0.28),
                  Colors.transparent,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Column(
              children: [
                Icon(Icons.emoji_events, size: 56, color: division.color),
                const SizedBox(height: 8),
                Text(
                  division.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  division.next != null
                      ? 'Топ-${LeagueDivision.promotionCount} переходят в «${division.next!.title}»'
                      : 'Высший дивизион FitStreak!',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: primaryColor),
                      ),
                      child: Text(
                        'Ваш недельный XP: ${state.weeklyXp}',
                        style: TextStyle(
                          color: primaryColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule,
                            size: 14,
                            color: Colors.white70,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            timeLeft,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ==================== СПИСОК ЛИДЕРОВ ====================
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
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.cloud_off, size: 64, color: Colors.white38),
                        SizedBox(height: 16),
                        Text(
                          'Не удалось загрузить лигу.\nПроверьте подключение к интернету.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 15),
                        ),
                      ],
                    ),
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'Пока нет участников.\nНачните тренироваться и станьте первым!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, fontSize: 15),
                      ),
                    ),
                  );
                }

                final users = snapshot.data!.docs;

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final data = users[index].data() as Map<String, dynamic>;
                    final isMe =
                        currentUser != null &&
                        users[index].id == currentUser.uid;
                    final zone = division.zoneForRank(index, users.length);

                    Color rankColor = Colors.white70;
                    IconData? medalIcon;
                    if (index == 0) {
                      rankColor = Colors.amber;
                      medalIcon = Icons.military_tech;
                    } else if (index == 1) {
                      rankColor = Colors.grey[300]!;
                      medalIcon = Icons.military_tech;
                    } else if (index == 2) {
                      rankColor = Colors.brown[300]!;
                      medalIcon = Icons.military_tech;
                    }

                    final name = (data['user_name'] as String? ?? 'Атлет');
                    final xp = (data['weekly_xp'] as num?)?.toInt() ?? 0;

                    final borderColor = isMe
                        ? primaryColor
                        : (zone == LeagueZone.promotion
                              ? Colors.green.withValues(alpha: 0.45)
                              : (zone == LeagueZone.demotion
                                    ? Colors.redAccent.withValues(alpha: 0.45)
                                    : Colors.grey[850]!));

                    return Column(
                      children: [
                        if (index == 0 && division.next != null)
                          _zoneBanner(
                            '▲ Зона повышения (Топ-${LeagueDivision.promotionCount})',
                            Colors.greenAccent,
                          ),
                        if (division.previous != null &&
                            users.length >= 10 &&
                            index ==
                                users.length - LeagueDivision.demotionCount)
                          _zoneBanner('▼ Зона вылета', Colors.redAccent),
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? primaryColor.withValues(alpha: 0.15)
                                : const Color(0xFF1E1E1E),
                            border: Border.all(color: borderColor),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 30,
                                child: medalIcon != null
                                    ? Icon(medalIcon, color: rankColor)
                                    : Text(
                                        '${index + 1}',
                                        style: TextStyle(
                                          color: rankColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 12),
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: Colors.grey[800],
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : 'A',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  isMe ? '$name (вы)' : name,
                                  style: TextStyle(
                                    color: isMe ? primaryColor : Colors.white,
                                    fontWeight: isMe
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    fontSize: 16,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '$xp XP',
                                style: const TextStyle(
                                  color: Colors.amberAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ],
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

  Widget _zoneBanner(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Divider(color: color.withValues(alpha: 0.4))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(child: Divider(color: color.withValues(alpha: 0.4))),
        ],
      ),
    );
  }
}
