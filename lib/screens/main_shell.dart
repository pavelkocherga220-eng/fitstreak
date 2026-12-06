import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/app_theme.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import 'home_screen.dart';
import 'league_screen.dart';
import 'path_screen.dart';
import 'profile_screen.dart';
import 'workout_player_screen.dart';

/// Главная оболочка приложения с 4 вкладками: Путь, Таймер, Лига, Профиль.
class MainShell extends ConsumerStatefulWidget {
  final AppThemeData currentTheme;
  final List<AppThemeData> themes;
  final int selectedThemeIndex;
  final ValueChanged<int> onThemeChanged;
  final bool autoStartIntroWorkout;

  const MainShell({
    super.key,
    required this.currentTheme,
    required this.themes,
    required this.selectedThemeIndex,
    required this.onThemeChanged,
    this.autoStartIntroWorkout = false,
  });

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.autoStartIntroWorkout) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _launchIntroLesson());
    }
  }

  Future<void> _launchIntroLesson() async {
    try {
      final catalog = await ref.read(courseCatalogProvider.future);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => WorkoutPlayerScreen(
            lesson: catalog.emergencyLesson,
            catalog: catalog,
            primaryColor: widget.currentTheme.primary,
            secondaryColor: widget.currentTheme.secondary,
          ),
        ),
      );
    } catch (e) {
      debugPrint('launchIntroLesson error: $e');
    }
  }

  void _openThemeSelector() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '🎨 Тема оформления',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            ...List.generate(widget.themes.length, (i) {
              final theme = widget.themes[i];
              final selected = widget.selectedThemeIndex == i;
              return ListTile(
                leading: CircleAvatar(backgroundColor: theme.primary, radius: 14),
                title: Text(
                  theme.name,
                  style: TextStyle(
                    color: selected ? theme.primary : Colors.white,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                trailing: selected
                    ? Icon(Icons.check_circle, color: theme.primary)
                    : null,
                onTap: () {
                  widget.onThemeChanged(i);
                  Navigator.pop(sheetCtx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _exportData() async {
    final jsonString = ref.read(streakProvider.notifier).exportJson();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (_) => _ExportJsonDialog(
        jsonString: jsonString,
        primaryColor: widget.currentTheme.primary,
        onCopied: () => messenger.showSnackBar(
          const SnackBar(content: Text('Бэкап скопирован')),
        ),
      ),
    );
  }

  Future<void> _importData() async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportJsonDialog(),
    );
    if (raw == null || !mounted) return;
    try {
      await ref.read(streakProvider.notifier).importJson(raw);
      messenger.showSnackBar(
        const SnackBar(content: Text('Данные восстановлены')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Ошибка импорта')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          PathScreen(
            primaryColor: widget.currentTheme.primary,
            secondaryColor: widget.currentTheme.secondary,
          ),
          StreakHomeScreen(
            currentTheme: widget.currentTheme,
            themes: widget.themes,
            selectedThemeIndex: widget.selectedThemeIndex,
            onThemeChanged: widget.onThemeChanged,
          ),
          LeagueScreen(
            primaryColor: widget.currentTheme.primary,
            secondaryColor: widget.currentTheme.secondary,
          ),
          ProfileScreen(
            primaryColor: widget.currentTheme.primary,
            secondaryColor: widget.currentTheme.secondary,
            onExport: _exportData,
            onImport: _importData,
            onTheme: _openThemeSelector,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF1A1A1A),
        indicatorColor: widget.currentTheme.primary.withValues(alpha: 0.25),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.route_outlined),
            selectedIcon: const Icon(Icons.route),
            label: s.tabPath,
          ),
          NavigationDestination(
            icon: const Icon(Icons.timer_outlined),
            selectedIcon: const Icon(Icons.timer),
            label: s.tabTimer,
          ),
          NavigationDestination(
            icon: const Icon(Icons.emoji_events_outlined),
            selectedIcon: const Icon(Icons.emoji_events),
            label: s.tabLeague,
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: s.tabProfile,
          ),
        ],
      ),
    );
  }
}

class _ExportJsonDialog extends StatefulWidget {
  final String jsonString;
  final Color primaryColor;
  final VoidCallback onCopied;

  const _ExportJsonDialog({
    required this.jsonString,
    required this.primaryColor,
    required this.onCopied,
  });

  @override
  State<_ExportJsonDialog> createState() => _ExportJsonDialogState();
}

class _ExportJsonDialogState extends State<_ExportJsonDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.jsonString);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      title: const Text('💾 Экспорт данных',
          style: TextStyle(color: Colors.white)),
      content: TextField(
        readOnly: true,
        maxLines: 8,
        controller: _controller,
        style: const TextStyle(color: Colors.greenAccent, fontSize: 11),
        decoration: InputDecoration(
          filled: true,
          fillColor: Colors.black38,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.jsonString));
            if (!context.mounted) return;
            Navigator.pop(context);
            widget.onCopied();
          },
          child: const Text('Копировать',
              style: TextStyle(color: Colors.lightBlueAccent)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: widget.primaryColor),
          onPressed: () => Navigator.pop(context),
          child: const Text('Закрыть', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

class _ImportJsonDialog extends StatefulWidget {
  const _ImportJsonDialog();

  @override
  State<_ImportJsonDialog> createState() => _ImportJsonDialogState();
}

class _ImportJsonDialogState extends State<_ImportJsonDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      title: const Text('📥 Импорт данных',
          style: TextStyle(color: Colors.white)),
      content: TextField(
        controller: _controller,
        maxLines: 8,
        style: const TextStyle(color: Colors.white, fontSize: 11),
        decoration: InputDecoration(
          hintText: 'Вставьте код...',
          filled: true,
          fillColor: Colors.black38,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
          onPressed: () => Navigator.pop(context, _controller.text),
          child:
              const Text('Восстановить', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
