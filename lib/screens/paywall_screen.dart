import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../models/cosmetic_item.dart' show resolveAccentPalette;
import '../providers/theme_provider.dart' show effectiveAccentThemeIdProvider;
import '../services/analytics_service.dart';
import '../services/notification_service.dart';
import '../services/paywall_navigator.dart';
import '../services/remote_config_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_button.dart';

export '../services/paywall_navigator.dart' show PaywallTrigger;

/// Экран подписки FitStreak Pro: Год (триал из RemoteConfig), Месяц и Навсегда (Lifetime).
class PaywallScreen extends ConsumerStatefulWidget {
  final Color primaryColor;
  final PaywallTrigger trigger;
  final String? courseTitle;

  const PaywallScreen({
    super.key,
    required this.primaryColor,
    this.trigger = PaywallTrigger.general,
    this.courseTitle,
  });

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  static const Color _proGoldDark = Color(0xFFF5B731);
  static const Color _proGoldLight = Color(0xFFB45309);

  Color _goldColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? _proGoldDark
          : _proGoldLight;

  ProPlan _selectedPlan = ProPlan.yearly;

  @override
  void initState() {
    super.initState();
    unawaited(
      AnalyticsService.logPaywallViewed(
        trigger: widget.trigger.analyticsName,
        courseTitle: widget.courseTitle,
      ),
    );
  }

  Future<void> _openUrl(Uri url) async {
    final s = AppStrings.of(context);
    try {
      final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t('Не удалось открыть ссылку', 'Could not open link'),
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('Не удалось открыть ссылку', 'Could not open link'),
          ),
        ),
      );
    }
  }

  Future<void> _onSubscribe() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final notifier = ref.read(subscriptionProvider.notifier);
    final success = await notifier.purchase(_selectedPlan, isEn: s.isEn);
    if (!mounted) return;
    if (success) {
      unawaited(
        AnalyticsService.logSubscriptionStarted(
          planId: _selectedPlan.id,
          trigger: widget.trigger.analyticsName,
        ),
      );
      final trialDays = RemoteConfigService.current.paywallTrialDays;
      if (_selectedPlan == ProPlan.yearly && trialDays >= 3) {
        final accentColor = resolveAccentPalette(
          ref.read(effectiveAccentThemeIdProvider),
          brightness: Brightness.dark,
        ).primary;
        unawaited(
          scheduleTrialReminder(
            isEn: s.isEn,
            trialDays: trialDays,
            accentColor: accentColor,
          ),
        );
        unawaited(
          AnalyticsService.logTrialReminderScheduled(trialDays: trialDays),
        );
      }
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
      unawaited(
        AnalyticsService.logPurchaseFailed(
          planId: _selectedPlan.id,
          reason: err ?? 'cancelled_or_failed',
        ),
      );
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
      unawaited(AnalyticsService.logSubscriptionRestored());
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

  void _selectPlan(ProPlan plan) {
    if (_selectedPlan == plan) return;
    setState(() => _selectedPlan = plan);
    unawaited(
      AnalyticsService.logPaywallPlanSelected(
        planId: plan.id,
        trigger: widget.trigger.analyticsName,
      ),
    );
  }

  String _headline(AppStrings s, RemoteConfigValues rc) {
    final title = widget.courseTitle?.trim();
    switch (widget.trigger) {
      case PaywallTrigger.postFirstWorkout:
        return s.t(
          'Отличный старт! Закрепи ритм с Pro',
          'Great start! Lock in your habit with Pro',
        );
      case PaywallTrigger.lockedCourseDay:
        return title != null && title.isNotEmpty
            ? s.t('Открой курс «$title»', 'Unlock “$title”')
            : s.t('Открой полную программу курса', 'Unlock the full course');
      case PaywallTrigger.postProDay1:
        return title != null && title.isNotEmpty
            ? s.t('День 1 «$title» пройден!', 'Day 1 of “$title” complete!')
            : s.t('День 1 пройден — открой весь курс', 'Day 1 done — unlock full course');
      case PaywallTrigger.customCircuitLimit:
        return s.t('Безлимитные свои круги', 'Unlimited Custom Circuits');
      case PaywallTrigger.smartCoach:
        return s.t('Расширенный Умный коуч', 'Extended Smart Coach');
      case PaywallTrigger.advancedAnalytics:
        return s.t('Углублённая аналитика прогресса', 'Advanced Progress Analytics');
      case PaywallTrigger.proPersonalization:
        return s.t('Премиум-скин «Золотой чемпион»', 'Gold Champion Icon Skin');
      case PaywallTrigger.streakRepairOffer:
        return s.t('Сохрани свой стрик с Pro', 'Save Your Streak with Pro');
      case PaywallTrigger.general:
      case PaywallTrigger.profileBanner:
      case PaywallTrigger.homeBanner:
        return rc.paywallHeadline;
    }
  }

  String _subtitle(AppStrings s, RemoteConfigValues rc) {
    if (rc.paywallSubtitle.isNotEmpty &&
        (widget.trigger == PaywallTrigger.general ||
            widget.trigger == PaywallTrigger.profileBanner ||
            widget.trigger == PaywallTrigger.homeBanner)) {
      return rc.paywallSubtitle;
    }
    final trialDays = rc.paywallTrialDays;
    switch (widget.trigger) {
      case PaywallTrigger.postFirstWorkout:
        return trialDays > 0
            ? s.t(
                '$trialDays дней бесплатно на все 10 курсов, защиту стрика и безлимитный таймер',
                '$trialDays days free for all 10 courses, streak freezes & unlimited custom circuits',
              )
            : s.t(
                'Все 10 курсов, защита стрика и безлимитный таймер тренировок',
                'Unlock all 10 courses, streak freezes & unlimited custom circuits',
              );
      case PaywallTrigger.lockedCourseDay:
        return trialDays > 0
            ? s.t(
                'День 1 открыт бесплатно — продолжай весь курс с триалом $trialDays дн.',
                'Day 1 is always free — unlock all remaining days with a $trialDays-day free trial',
              )
            : s.t(
                'День 1 открыт бесплатно — открой полную программу курса с Pro',
                'Day 1 is always free — unlock all remaining days with Pro',
              );
      case PaywallTrigger.postProDay1:
        return trialDays > 0
            ? s.t(
                'Продолжай с Дня 2 и сохраняй прогресс · первые $trialDays дней бесплатно',
                'Continue to Day 2 and keep your momentum · first $trialDays days free',
              )
            : s.t(
                'Продолжай с Дня 2 и сохраняй прогресс вместе с FitStreak Pro',
                'Continue to Day 2 and keep your momentum with FitStreak Pro',
              );
      case PaywallTrigger.customCircuitLimit:
        return s.t(
          'До 10 пресетов, 20 упражнений и 1–20 кругов плюс доступ ко всем курсам',
          'Up to 10 presets, 20 exercises & 1–20 laps plus all guided courses',
        );
      case PaywallTrigger.smartCoach:
        return s.t(
          'Адаптивное повышение нагрузки и персональные советы по курсу',
          'Adaptive progression and personalized course recommendations',
        );
      case PaywallTrigger.advancedAnalytics:
        return s.t(
          'Глубокие отчёты и тренды · базовая аналитика и лиги всегда бесплатны',
          'Deep insights & trends · basic stats and leagues are always free',
        );
      case PaywallTrigger.proPersonalization:
        return s.t(
          'Открой скин иконки «Золотой чемпион» и все преимущества FitStreak Pro',
          'Unlock the Gold Champion icon skin and all FitStreak Pro benefits',
        );
      case PaywallTrigger.streakRepairOffer:
        return s.t(
          '1 бесплатная починка стрика каждый месяц и 2 автозаморозки',
          '1 free streak repair every month plus 2 auto-freezes',
        );
      case PaywallTrigger.general:
      case PaywallTrigger.profileBanner:
      case PaywallTrigger.homeBanner:
        return s.t(
          'Все 10 курсов, Умный коуч и расширенная защита стрика',
          'All 10 courses, Smart Coach & extended streak protection',
        );
    }
  }

  String _ctaLabel(AppStrings s, RemoteConfigValues rc) {
    final trialDays = rc.paywallTrialDays;
    switch (_selectedPlan) {
      case ProPlan.yearly:
        return trialDays > 0
            ? s.t('Попробовать $trialDays дней бесплатно', 'Try $trialDays days free')
            : s.t('Оформить FitStreak Pro', 'Subscribe to FitStreak Pro');
      case ProPlan.monthly:
        return s.t('Оформить FitStreak Pro', 'Subscribe to FitStreak Pro');
      case ProPlan.lifetime:
        return s.t('Открыть навсегда', 'Unlock Lifetime Access');
    }
  }

  String _billingNote(
    AppStrings s,
    RemoteConfigValues rc,
    StoreConfig storeConfig,
  ) {
    final trialDays = rc.paywallTrialDays;
    switch (_selectedPlan) {
      case ProPlan.yearly:
        return trialDays > 0
            ? s.t(
                '$trialDays дней бесплатно, затем автопродление раз в год. Отмена в любой момент в ${storeConfig.storeName}.',
                '$trialDays days free, then renews annually. Cancel anytime in ${storeConfig.storeName}.',
              )
            : s.t(
                'Автопродление раз в год. Отмена в любой момент в ${storeConfig.storeName}.',
                'Auto-renews annually. Cancel anytime in ${storeConfig.storeName}.',
              );
      case ProPlan.monthly:
        return s.t(
          'Автопродление каждый месяц. Отмена в любой момент в ${storeConfig.storeName}.',
          'Auto-renews monthly. Cancel anytime in ${storeConfig.storeName}.',
        );
      case ProPlan.lifetime:
        return s.t(
          'Единоразовая покупка без подписок и автосписаний. Полный доступ навсегда.',
          'One-time purchase with no recurring charges. Full access forever.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final sub = ref.watch(subscriptionProvider);
    final storeConfig = ref.watch(storeConfigProvider);
    final rc = RemoteConfigService.current;
    final gold = _goldColor(context);
    final showTimeline = _selectedPlan == ProPlan.yearly &&
        rc.paywallShowTrialTimeline &&
        rc.paywallTrialDays > 0;

    final canPurchase = !sub.isLoading &&
        storeConfig.billingEnabled &&
        sub.hasOfferingsFor(_selectedPlan);
    final unavailableLabel = s.t('Недоступно', 'Unavailable');
    final monthlyEq = sub.formattedMonthlyEquivalent(s);

    final benefits = [
      (
        icon: Icons.route_rounded,
        title: s.t('Все тематические курсы', 'All guided courses'),
        subtitle: s.t(
          'Все 10 курсов и 60-дневная трансформация · День 1 открыт бесплатно',
          'All 10 courses & 60-day transformation · Day 1 open free',
        ),
      ),
      (
        icon: Icons.psychology_rounded,
        title: s.t('Умный коуч и глубокая аналитика', 'Smart Coach & deep analytics'),
        subtitle: s.t(
          'Адаптация нагрузки и тренды · базовая статистика и лиги всегда бесплатны',
          'Adaptive pacing & trends · basic stats and leagues stay free forever',
        ),
      ),
      (
        icon: Icons.tune_rounded,
        title: s.t('Конструктор кругов', 'Custom circuit builder'),
        subtitle: s.t(
          'До 10 пресетов, 20 упражнений и 1–20 кругов (Free — 1 пресет и до 3 упр.)',
          'Up to 10 presets, 20 exercises & 1–20 laps (Free — 1 preset, 3 ex.)',
        ),
      ),
      (
        icon: Icons.ac_unit_rounded,
        title: s.t('Расширенная защита стрика', 'Extended streak protection'),
        subtitle: s.t(
          '2 автозаморозки и 1 бесплатная починка в месяц · скин «Золотой чемпион»',
          '2 auto-freezes & 1 free repair/month · Gold Champion icon skin',
        ),
      ),
      if (storeConfig.adsSupported)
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
        toolbarHeight: 46,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: c.textPrimary),
          onPressed: () {
            unawaited(
              AnalyticsService.logPaywallDismissed(
                trigger: widget.trigger.analyticsName,
              ),
            );
            Navigator.pop(context, false);
          },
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        gold.withValues(alpha: 0.24),
                        gold.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          gold.withValues(alpha: 0.22),
                          c.primary.withValues(alpha: 0.14),
                        ],
                      ),
                      border: Border.all(
                        color: gold.withValues(alpha: 0.6),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: gold.withValues(alpha: 0.2),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      size: 28,
                      color: gold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _headline(s, rc),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -0.5,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _subtitle(s, rc),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 12.5,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),

              // Список преимуществ
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.border, width: 1),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < benefits.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: (i == 0 ? gold : c.primary)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(
                                benefits[i].icon,
                                color: i == 0 ? gold : c.primary,
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    benefits[i].title,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    benefits[i].subtitle,
                                    style: TextStyle(
                                      color: c.textSecondary,
                                      fontSize: 11.5,
                                      height: 1.25,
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
              const SizedBox(height: 12),

              // Value Anchor Banner перед карточками тарифов (только при наличии реальных оферт)
              if (monthlyEq != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: gold.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: gold.withValues(alpha: 0.44),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_offer_rounded,
                        color: gold,
                        size: 18,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          s.t(
                            '$monthlyEq по годовому плану — в 15× дешевле абонемента в зал',
                            '$monthlyEq on Annual — cheaper than a single gym day pass',
                          ),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // 2 главных тарифа (Год с триалом + Месяц) + компактный Lifetime
              for (final plan in const [ProPlan.yearly, ProPlan.monthly])
                _PlanCard(
                  plan: plan,
                  priceText: sub.realPriceFor(plan) ?? unavailableLabel,
                  badgeText: plan.localizedBadge(
                    s,
                    monthlyEquivalent: monthlyEq,
                    discountPercent: sub.computedYearlyDiscountPercent,
                    trialDays: rc.paywallTrialDays,
                  ),
                  selected: _selectedPlan == plan,
                  goldAccent: gold,
                  onTap: () => _selectPlan(plan),
                ),

              if (showTimeline) ...[
                _TrialTimelineCard(
                  trialDays: rc.paywallTrialDays,
                  zeroPriceLabel: s.t('0 ₽', '\$0'),
                  goldAccent: gold,
                ),
                const SizedBox(height: 8),
              ],

              if (rc.paywallShowLifetime)
                _CompactLifetimeTile(
                  priceText: sub.realPriceFor(ProPlan.lifetime) ?? unavailableLabel,
                  selected: _selectedPlan == ProPlan.lifetime,
                  goldAccent: gold,
                  onTap: () => _selectPlan(ProPlan.lifetime),
                ),

              if (!sub.hasAnyOfferings) ...[
                const SizedBox(height: 4),
                Text(
                  storeConfig.isAppGallery
                      ? s.t(
                          'Оплата недоступна в этой версии AppGallery.',
                          'Billing is unavailable in this AppGallery version.',
                        )
                      : s.t(
                          'Цены стора временно недоступны. Попробуйте позже.',
                          'Store prices are temporarily unavailable. Please try again later.',
                        ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],

              const SizedBox(height: 6),
              Tactile3DButton(
                height: 50,
                onPressed: canPurchase ? _onSubscribe : null,
                isLoading: sub.isLoading,
                color: c.primary,
                label: _ctaLabel(s, rc),
              ),
              const SizedBox(height: 8),
              Text(
                _billingNote(s, rc, storeConfig),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.textMuted,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  InkWell(
                    onTap: () => _openUrl(
                      LegalConfig.privacyPolicyUrlForLocale(
                        Localizations.maybeLocaleOf(context),
                      ),
                    ),
                    child: Text(
                      s.privacyPolicy,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 11.5,
                        decoration: TextDecoration.underline,
                        decorationColor: c.textSecondary,
                      ),
                    ),
                  ),
                  Text('·', style: TextStyle(color: c.textMuted)),
                  InkWell(
                    onTap: () => _openUrl(
                      LegalConfig.termsOfUseUrlForLocale(
                        Localizations.maybeLocaleOf(context),
                      ),
                    ),
                    child: Text(
                      s.termsOfUse,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 11.5,
                        decoration: TextDecoration.underline,
                        decorationColor: c.textSecondary,
                      ),
                    ),
                  ),
                ],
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
  final String badgeText;
  final bool selected;
  final Color goldAccent;
  final VoidCallback onTap;

  const _PlanCard({
    required this.plan,
    required this.priceText,
    required this.badgeText,
    required this.selected,
    required this.goldAccent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final tag = plan.pillTag(s);
    final isLifetime = plan == ProPlan.lifetime;
    // Единая иерархия: коралловый для главного плана и действия, тёплое золото для Pro/Lifetime.
    final tagColor = isLifetime ? goldAccent : c.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                  Wrap(
                    spacing: 7,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        plan.localizedTitle(s),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      if (tag != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tagColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: tagColor.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              color: tagColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    badgeText,
                    style: TextStyle(
                      color: selected ? c.primary : c.textSecondary,
                      fontSize: 11.5,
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
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrialTimelineCard extends StatelessWidget {
  final int trialDays;
  final String zeroPriceLabel;
  final Color goldAccent;

  const _TrialTimelineCard({
    required this.trialDays,
    required this.zeroPriceLabel,
    required this.goldAccent,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final reminderDay = (trialDays - 2).clamp(1, trialDays);

    final steps = [
      (
        icon: Icons.lock_open_rounded,
        title: s.t('Сегодня', 'Today'),
        subtitle: zeroPriceLabel,
        accent: c.success,
      ),
      (
        icon: Icons.notifications_active_outlined,
        title: s.t('День $reminderDay', 'Day $reminderDay'),
        subtitle: s.t('Напомним', 'Reminder'),
        accent: goldAccent,
      ),
      (
        icon: Icons.autorenew_rounded,
        title: s.t('День $trialDays', 'Day $trialDays'),
        subtitle: s.t('Продление', 'Renewal'),
        accent: c.primary,
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(steps[i].icon, size: 14, color: steps[i].accent),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          steps[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          steps[i].subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (i < steps.length - 1)
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: c.textMuted,
              ),
          ],
        ],
      ),
    );
  }
}

class _CompactLifetimeTile extends StatelessWidget {
  final String priceText;
  final bool selected;
  final Color goldAccent;
  final VoidCallback onTap;

  const _CompactLifetimeTile({
    required this.priceText,
    required this.selected,
    required this.goldAccent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        borderColor: selected ? goldAccent : c.border,
        backgroundColor: selected
            ? goldAccent.withValues(alpha: 0.10)
            : c.surface,
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? goldAccent : c.textMuted,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ProPlan.lifetime.localizedTitle(s),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    s.t('Разовая покупка без подписок', 'One-time, no renewal'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  priceText,
                  maxLines: 1,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}