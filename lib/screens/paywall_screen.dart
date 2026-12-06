import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/analytics_service.dart';
import '../services/remote_config_service.dart';
import '../services/subscription_service.dart';

/// Экран подписки FitStreak Pro с 7-дневным триалом и выбором плана.
class PaywallScreen extends ConsumerStatefulWidget {
  final Color primaryColor;

  const PaywallScreen({
    super.key,
    required this.primaryColor,
  });

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  ProPlan _selectedPlan = ProPlan.yearly;

  static const _benefits = [
    (
      icon: Icons.route,
      title: 'Все тематические курсы',
      subtitle: 'Здоровая спина, кардио без прыжков и новые программы',
    ),
    (
      icon: Icons.ac_unit,
      title: '2 автозаморозки каждый месяц',
      subtitle: 'Стрик под надёжной защитой в загруженные дни',
    ),
    (
      icon: Icons.tune,
      title: 'Безлимитные свои круги',
      subtitle: 'Создавайте любые интервальные комплексы без ограничений',
    ),
    (
      icon: Icons.block,
      title: 'Никакой рекламы',
      subtitle: 'Чистый фокус на тренировках и прогрессе',
    ),
  ];

  @override
  void initState() {
    super.initState();
    AnalyticsService.logPaywallViewed();
  }

  Future<void> _onSubscribe() async {
    final notifier = ref.read(subscriptionProvider.notifier);
    final success = await notifier.purchase(_selectedPlan);
    if (!mounted) return;
    if (success) {
      AnalyticsService.logSubscriptionStarted(planId: _selectedPlan.id);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🎉 Добро пожаловать в FitStreak Pro!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      final err = ref.read(subscriptionProvider).errorMessage;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err)),
        );
      }
    }
  }

  Future<void> _onRestore() async {
    final notifier = ref.read(subscriptionProvider.notifier);
    final restored = await notifier.restorePurchases();
    if (!mounted) return;
    if (restored) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Подписка FitStreak Pro восстановлена!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      final err = ref.read(subscriptionProvider).errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err ?? 'Активных подписок не найдено.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context, false),
        ),
        actions: [
          TextButton(
            onPressed: sub.isLoading ? null : _onRestore,
            child: const Text(
              'Восстановить',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.workspace_premium,
                  size: 64, color: Colors.amber),
              const SizedBox(height: 12),
              Text(
                RemoteConfigService.current.paywallHeadline,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '7 дней бесплатно, затем автопродление. Отмена в любой момент в Google Play.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 24),

              // Список преимуществ
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1E1E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey[850]!),
                ),
                child: Column(
                  children: [
                    for (final b in _benefits)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor:
                                  Colors.amber.withValues(alpha: 0.18),
                              child: Icon(b.icon,
                                  color: Colors.amber, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    b.subtitle,
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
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
              ),
              const SizedBox(height: 20),

              // Выбор тарифа
              for (final plan in ProPlan.values)
                _PlanCard(
                  plan: plan,
                  selected: _selectedPlan == plan,
                  primaryColor: widget.primaryColor,
                  onTap: () => setState(() => _selectedPlan = plan),
                ),

              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: sub.isLoading ? null : _onSubscribe,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: sub.isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : Text(
                        _selectedPlan == ProPlan.yearly
                            ? 'Попробовать 7 дней бесплатно'
                            : 'Оформить FitStreak Pro',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final ProPlan plan;
  final bool selected;
  final Color primaryColor;
  final VoidCallback onTap;

  const _PlanCard({
    required this.plan,
    required this.selected,
    required this.primaryColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected
              ? Colors.amber.withValues(alpha: 0.14)
              : const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? Colors.amber : Colors.grey[850]!,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? Colors.amber : Colors.grey,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plan.badge,
                    style: TextStyle(
                      color: selected ? Colors.amberAccent : Colors.white60,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              plan.priceFallback,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
