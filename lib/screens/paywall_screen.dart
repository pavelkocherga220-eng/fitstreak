import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../services/analytics_service.dart';
import '../services/remote_config_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';

/// Экран подписки FitStreak Pro с 7-дневным триалом, поддержкой Dark/Light и RU/EN.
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

  @override
  void initState() {
    super.initState();
    AnalyticsService.logPaywallViewed();
  }

  Future<void> _onSubscribe() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final notifier = ref.read(subscriptionProvider.notifier);
    final success = await notifier.purchase(_selectedPlan, isEn: s.isEn);
    if (!mounted) return;
    if (success) {
      AnalyticsService.logSubscriptionStarted(planId: _selectedPlan.id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('Добро пожаловать в FitStreak Pro!', 'Welcome to FitStreak Pro!'),
          ),
          backgroundColor: c.success,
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
    final s = AppStrings.of(context);
    final c = context.appColors;
    final notifier = ref.read(subscriptionProvider.notifier);
    final restored = await notifier.restorePurchases(isEn: s.isEn);
    if (!mounted) return;
    if (restored) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Подписка FitStreak Pro восстановлена!',
              'FitStreak Pro subscription restored!',
            ),
          ),
          backgroundColor: c.success,
        ),
      );
      Navigator.pop(context, true);
    } else {
      final err = ref.read(subscriptionProvider).errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err ??
                s.t(
                  'Активных подписок не найдено.',
                  'No active subscriptions found.',
                ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final sub = ref.watch(subscriptionProvider);

    final benefits = [
      (
        icon: Icons.route_rounded,
        title: s.t('Все тематические курсы', 'All guided courses'),
        subtitle: s.t(
          'Здоровая спина, кардио без прыжков и 60-дневная трансформация',
          'Healthy back, low-impact cardio & 60-day transformation',
        ),
      ),
      (
        icon: Icons.ac_unit_rounded,
        title: s.t('2 автозаморозки каждый месяц', '2 streak freezes every month'),
        subtitle: s.t(
          'Стрик под надёжной защитой в загруженные дни',
          'Keep your streak safe even on busy days',
        ),
      ),
      (
        icon: Icons.tune_rounded,
        title: s.t('Безлимитные свои круги', 'Unlimited custom circuits'),
        subtitle: s.t(
          'Создавайте любые интервальные комплексы без ограничений',
          'Build any custom interval workouts without limits',
        ),
      ),
      (
        icon: Icons.block_rounded,
        title: s.t('Никакой рекламы', 'Zero ads'),
        subtitle: s.t(
          'Чистый фокус на тренировках и прогрессе',
          'Pure focus on your training and progress',
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: c.textPrimary),
          onPressed: () => Navigator.pop(context, false),
        ),
        actions: [
          TextButton(
            onPressed: sub.isLoading ? null : _onRestore,
            child: Text(
              s.t('Восстановить', 'Restore'),
              style: TextStyle(
                color: c.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.warning.withValues(alpha: 0.14),
                    border: Border.all(
                      color: c.warning.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    size: 36,
                    color: c.warning,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                RemoteConfigService.current.paywallHeadline,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.t(
                  '7 дней бесплатно, затем автопродление. Отмена в любой момент в Google Play.',
                  '7 days free, then auto-renews. Cancel anytime in Google Play.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 22),

              // Список преимуществ
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < benefits.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: c.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                benefits[i].icon,
                                color: c.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    benefits[i].title,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    benefits[i].subtitle,
                                    style: TextStyle(
                                      color: c.textSecondary,
                                      fontSize: 12,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i < benefits.length - 1)
                        Divider(height: 1, color: c.border),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Выбор тарифа
              for (final plan in ProPlan.values)
                _PlanCard(
                  plan: plan,
                  priceText: sub.priceFor(plan, s),
                  selected: _selectedPlan == plan,
                  onTap: () => setState(() => _selectedPlan = plan),
                ),

              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: sub.isLoading ? null : _onSubscribe,
                child: sub.isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _selectedPlan == ProPlan.yearly
                            ? s.t(
                                'Попробовать 7 дней бесплатно',
                                'Try 7 days free',
                              )
                            : s.t(
                                'Оформить FitStreak Pro',
                                'Subscribe to FitStreak Pro',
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
  final String priceText;
  final bool selected;
  final VoidCallback onTap;

  const _PlanCard({
    required this.plan,
    required this.priceText,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(15),
        borderColor: selected ? c.primary : c.border,
        backgroundColor: selected
            ? c.primary.withValues(alpha: 0.10)
            : c.surface,
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? c.primary : c.textMuted,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.localizedTitle(s),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plan.localizedBadge(s),
                    style: TextStyle(
                      color: selected ? c.primary : c.textSecondary,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              priceText,
              style: TextStyle(
                color: c.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}