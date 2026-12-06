import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';

/// Обязательный медицинский и правовой дисклеймер при первом запуске.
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

  Future<void> _openLink(Uri url) async {
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть ссылку')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              Icon(
                Icons.health_and_safety_outlined,
                size: 64,
                color: widget.primaryColor,
              ),
              const SizedBox(height: 16),
              const Text(
                'Перед началом тренировок',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E1E),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey[850]!),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '• FitStreak не является медицинским приложением и не заменяет консультацию врача или тренера.',
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 12),
                        Text(
                          '• Если у вас есть хронические заболевания, травмы суставов, спины или сердечно-сосудистой системы, проконсультируйтесь со специалистом до начала занятий.',
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 12),
                        Text(
                          '• Немедленно прекратите тренировку при появлении резкой боли, головокружения, тошноты или нехватки дыхания.',
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                        SizedBox(height: 12),
                        Text(
                          '• Вы выполняете физические упражнения добровольно и несёте ответственность за выбор безопасной нагрузки.',
                          style: TextStyle(color: Colors.white70, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => _openLink(LegalConfig.privacyPolicyUrl),
                    child: const Text('Политика конфиденциальности'),
                  ),
                  const Text('·', style: TextStyle(color: Colors.white38)),
                  TextButton(
                    onPressed: () => _openLink(LegalConfig.termsOfUseUrl),
                    child: const Text('Условия'),
                  ),
                ],
              ),
              CheckboxListTile(
                value: _accepted,
                onChanged: (v) => setState(() => _accepted = v ?? false),
                activeColor: widget.primaryColor,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Я ознакомлен(а) с предупреждением и принимаю условия использования',
                  style: TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _accepted ? widget.onAccepted : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.primaryColor,
                  disabledBackgroundColor: Colors.grey[800],
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Принять и продолжить',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
