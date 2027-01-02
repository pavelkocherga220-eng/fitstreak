import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

class DisclaimerScreen extends StatefulWidget {
  final Color primaryColor;
  final VoidCallback onAccepted;

  const DisclaimerScreen({
    super.key,
    required this.primaryColor,
    required this.onAccepted,
  });

  @override
  State<DisclaimerScreen> createState() => _DisclaimerScreenState();
}

class _DisclaimerScreenState extends State<DisclaimerScreen> {
  bool _accepted = false;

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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: c.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: c.primary.withValues(alpha: 0.4)),
                  ),
                  child: Icon(
                    Icons.health_and_safety_rounded,
                    color: c.primary,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                s.t('Перед началом\nтренировок', 'Before you start\ntraining'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  child: AppCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _BulletItem(
                          text: s.t(
                            'FitStreak не является медицинским приложением и не заменяет консультацию врача или тренера.',
                            'FitStreak is not a medical app and does not replace advice from a doctor or certified coach.',
                          ),
                        ),
                        const SizedBox(height: 14),
                        _BulletItem(
                          text: s.t(
                            'Если у вас есть хронические заболевания, травмы суставов, спины или сердечно-сосудистой системы, проконсультируйтесь со специалистом до начала занятий.',
                            'If you have chronic conditions, joint, back, or cardiovascular issues, consult a specialist before exercising.',
                          ),
                        ),
                        const SizedBox(height: 14),
                        _BulletItem(
                          text: s.t(
                            'Немедленно прекратите тренировку при появлении резкой боли, головокружения или дискомфорта.',
                            'Stop exercising immediately if you experience sharp pain, dizziness, or discomfort.',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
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
                      s.t('Политика конфиденциальности', 'Privacy Policy'),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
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
                      s.t('Условия использования', 'Terms of Use'),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: c.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(AppRadius.input),
                onTap: () => setState(() => _accepted = !_accepted),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Checkbox(
                        value: _accepted,
                        activeColor: c.primary,
                        side: BorderSide(color: c.textSecondary, width: 1.5),
                        onChanged: (v) =>
                            setState(() => _accepted = v ?? false),
                      ),
                      Expanded(
                        child: Text(
                          s.t(
                            'Я ознакомлен(а) с предупреждением и принимаю условия использования',
                            'I have read the notice and accept the terms of use',
                          ),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _accepted ? widget.onAccepted : null,
                child: Text(s.t('Принять и продолжить', 'Accept and Continue')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BulletItem extends StatelessWidget {
  final String text;

  const _BulletItem({required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.only(top: 7, right: 10),
          decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}
