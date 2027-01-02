part of 'home_screen.dart';

/// Редактор своего круга: у каждого упражнения своё название,
/// время работы и время отдыха (полная локализация RU / EN и Dark / Light).
extension _HomeCircuit on _StreakHomeScreenState {
  List<Widget> _buildCustomCircuitEditor(
    StreakState st,
    StreakNotifier notifier,
    VoidCallback refresh,
  ) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final circuit = st.customCircuit;
    final clampedLaps = st.customLaps.clamp(1, 20);
    final presets = st.effectiveCircuitPresets;
    final activePreset = st.activeCircuitPreset;
    final hasProAccess = ref.read(hasProAccessProvider);
    final maxPresets = hasProAccess
        ? CustomCircuitPreset.maxProPresets
        : CustomCircuitPreset.maxFreePresets;
    final total = IntervalPhase.build(
      circuit,
      clampedLaps,
    ).fold<int>(0, (sum, p) => sum + p.seconds);

    String localizeDefaultName(String raw) {
      if (!s.isEn) return raw;
      if (raw.trim() == 'Мой круг') return 'My circuit';
      final match = RegExp(r'^Упражнение\s+(\d+)$').firstMatch(raw.trim());
      if (match != null) return 'Exercise ${match.group(1)}';
      return raw;
    }

    return [
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final preset in presets) ...[
              ChoiceChip(
                label: Text(
                  localizeDefaultName(preset.name),
                  overflow: TextOverflow.ellipsis,
                ),
                selected: preset.id == activePreset.id,
                onSelected: (_) {
                  notifier.selectCircuitPreset(preset.id);
                  refresh();
                },
              ),
              const SizedBox(width: 6),
            ],
            if (presets.length < CustomCircuitPreset.maxProPresets)
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: Text(
                  !hasProAccess && presets.length >= maxPresets
                      ? s.t('Новый (PRO)', 'New (PRO)')
                      : s.t('Пресет', 'Preset'),
                ),
                onPressed: () async {
                  if (!hasProAccess && presets.length >= maxPresets) {
                    await PaywallNavigator.open(
                      context,
                      ref,
                      trigger: PaywallTrigger.customCircuitLimit,
                    );
                    if (!mounted) return;
                    refresh();
                    return;
                  }
                  final name = await _promptPresetNameDialog(
                    title: s.t('Новый пресет', 'New preset'),
                    initial: s.t(
                      'Круг ${presets.length + 1}',
                      'Circuit ${presets.length + 1}',
                    ),
                  );
                  if (!mounted || name == null || name.isEmpty) return;
                  notifier.createCircuitPreset(
                    name: name,
                    exercises: circuit,
                    laps: clampedLaps,
                  );
                  refresh();
                },
              ),
          ],
        ),
      ),
      if (presets.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () async {
                  final nextName = await _promptPresetNameDialog(
                    title: s.t('Переименовать пресет', 'Rename preset'),
                    initial: localizeDefaultName(activePreset.name),
                  );
                  if (!mounted || nextName == null || nextName.isEmpty) return;
                  notifier.renameCircuitPreset(activePreset.id, nextName);
                  refresh();
                },
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: Text(
                  s.t('Переименовать', 'Rename'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              if (presets.length > 1) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: c.danger,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    notifier.deleteCircuitPreset(activePreset.id);
                    refresh();
                  },
                  icon: const Icon(Icons.delete_outline, size: 15),
                  label: Text(
                    s.t('Удалить пресет', 'Delete preset'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      const SizedBox(height: 10),
      for (var i = 0; i < circuit.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: EdgeInsets.zero,
            backgroundColor: c.surfaceElevated,
            child: ListTile(
              onTap: () async {
                await _editExerciseDialog(
                  circuit,
                  i,
                  st.customLaps,
                  notifier,
                  refresh,
                );
              },
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: c.primary,
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(
                circuit[i].name.isEmpty
                    ? s.t('Без названия', 'Untitled')
                    : localizeDefaultName(circuit[i].name),
                style: TextStyle(color: c.textPrimary, fontSize: 14),
              ),
              subtitle: Text(
                s.t(
                  'Работа ${circuit[i].workSeconds} с · Отдых ${circuit[i].restSeconds} с',
                  'Work ${circuit[i].workSeconds}s · Rest ${circuit[i].restSeconds}s',
                ),
                style: TextStyle(color: c.textSecondary, fontSize: 12),
              ),
              trailing: circuit.length > 1
                  ? IconButton(
                      icon: Icon(Icons.delete_outline, color: c.danger),
                      onPressed: () {
                        final copy = List<CustomInterval>.from(circuit)
                          ..removeAt(i);
                        notifier.setCustomCircuit(copy, clampedLaps);
                        refresh();
                      },
                    )
                  : null,
            ),
          ),
        ),
      if (circuit.length < CustomCircuitPreset.maxProExercises)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                if (!ref.read(hasProAccessProvider) &&
                    circuit.length >= CustomCircuitPreset.maxFreeExercises) {
                  await PaywallNavigator.open(
                    context,
                    ref,
                    trigger: PaywallTrigger.customCircuitLimit,
                  );
                  if (!mounted) return;
                  refresh();
                  return;
                }
                final last = circuit.last;
                final copy = List<CustomInterval>.from(circuit)
                  ..add(
                    CustomInterval(
                      name: s.t(
                        'Упражнение ${circuit.length + 1}',
                        'Exercise ${circuit.length + 1}',
                      ),
                      workSeconds: last.workSeconds,
                      restSeconds: last.restSeconds,
                    ),
                  );
                notifier.setCustomCircuit(copy, clampedLaps);
                refresh();
                if (!mounted) return;
                await _editExerciseDialog(
                  copy,
                  copy.length - 1,
                  clampedLaps,
                  notifier,
                  refresh,
                );
              },
              icon: const Icon(Icons.add),
              label: Text(
                (!ref.read(hasProAccessProvider) &&
                        circuit.length >= CustomCircuitPreset.maxFreeExercises)
                    ? s.t('Добавить упражнение (PRO)', 'Add exercise (PRO)')
                    : s.t('Добавить упражнение', 'Add exercise'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                if (!ref.read(hasProAccessProvider) &&
                    circuit.length >= CustomCircuitPreset.maxFreeExercises) {
                  await PaywallNavigator.open(
                    context,
                    ref,
                    trigger: PaywallTrigger.customCircuitLimit,
                  );
                  if (!mounted) return;
                  refresh();
                  return;
                }
                final picked = await _pickExerciseFromLibrary();
                if (!mounted || picked == null) return;
                final last = circuit.last;
                final trimmedName = picked.name.length > CustomInterval.maxNameLength
                    ? picked.name.substring(0, CustomInterval.maxNameLength)
                    : picked.name;
                final copy = List<CustomInterval>.from(circuit)
                  ..add(
                    CustomInterval(
                      name: trimmedName,
                      workSeconds: last.workSeconds,
                      restSeconds: last.restSeconds,
                    ),
                  );
                notifier.setCustomCircuit(copy, clampedLaps);
                refresh();
              },
              icon: const Icon(Icons.menu_book_rounded, size: 18),
              label: Text(s.t('Из библиотеки', 'From library')),
            ),
          ],
        ),
      const SizedBox(height: 12),
      Text(
        s.t('Кругов: $clampedLaps', 'Laps: $clampedLaps'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600),
      ),
      Slider(
        value: clampedLaps.toDouble(),
        min: 1,
        max: 20,
        divisions: 19,
        activeColor: c.success,
        onChanged: (v) {
          notifier.setCustomCircuit(circuit, v.round().clamp(1, 20));
          refresh();
        },
      ),
      Text(
        s.t('Всего: ${_formatTime(total)}', 'Total: ${_formatTime(total)}'),
        style: TextStyle(color: c.textSecondary, fontSize: 13),
      ),
    ];
  }

  Future<void> _editExerciseDialog(
    List<CustomInterval> circuit,
    int index,
    int laps,
    StreakNotifier notifier,
    VoidCallback refresh,
  ) async {
    final updated = await showDialog<CustomInterval>(
      context: context,
      builder: (_) =>
          _EditExerciseDialog(roundNumber: index + 1, initial: circuit[index]),
    );
    if (!mounted) return;
    if (updated != null) {
      final copy = List<CustomInterval>.from(circuit);
      copy[index] = updated;
      notifier.setCustomCircuit(copy, laps.clamp(1, 20));
      refresh();
    }
  }

  Future<String?> _promptPresetNameDialog({
    required String title,
    required String initial,
  }) async {
    return showDialog<String>(
      context: context,
      builder: (_) => _PresetNameDialog(title: title, initial: initial),
    );
  }

  Future<Exercise?> _pickExerciseFromLibrary() async {
    final catalog = await ref.read(courseCatalogProvider.future);
    if (!mounted) return null;
    final exercises = catalog.exercises.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ExerciseLibrarySheet(exercises: exercises),
    );
  }
}

class _PresetNameDialog extends StatefulWidget {
  final String title;
  final String initial;

  const _PresetNameDialog({required this.title, required this.initial});

  @override
  State<_PresetNameDialog> createState() => _PresetNameDialogState();
}

class _PresetNameDialogState extends State<_PresetNameDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        widget.title,
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        controller: _ctrl,
        maxLength: CustomCircuitPreset.maxNameLength,
        autofocus: true,
        style: TextStyle(color: c.textPrimary),
        decoration: InputDecoration(
          labelText: s.t('Название пресета', 'Preset name'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: () {
            final name = _ctrl.text.trim();
            Navigator.pop(context, name.isEmpty ? null : name);
          },
          child: Text(s.t('Сохранить', 'Save')),
        ),
      ],
    );
  }
}

class _ExerciseLibrarySheet extends StatefulWidget {
  final List<Exercise> exercises;

  const _ExerciseLibrarySheet({required this.exercises});

  @override
  State<_ExerciseLibrarySheet> createState() => _ExerciseLibrarySheetState();
}

class _ExerciseLibrarySheetState extends State<_ExerciseLibrarySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final lower = _query.trim().toLowerCase();
    final filtered = lower.isEmpty
        ? widget.exercises
        : widget.exercises
            .where(
              (e) =>
                  e.name.toLowerCase().contains(lower) ||
                  e.muscleGroup.toLowerCase().contains(lower),
            )
            .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (_, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: c.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t(
                    'Библиотека упражнений (${widget.exercises.length})',
                    'Exercise library (${widget.exercises.length})',
                  ),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: TextStyle(color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: s.t('Поиск упражнения...', 'Search exercise...'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: scrollCtrl,
              itemCount: filtered.length,
              itemBuilder: (_, i) {
                final ex = filtered[i];
                return ListTile(
                  title: Text(
                    ex.name,
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                  subtitle: Text(
                    ex.muscleGroup,
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                  trailing: Icon(Icons.add_circle_outline_rounded, color: c.primary),
                  onTap: () => Navigator.pop(context, ex),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EditExerciseDialog extends StatefulWidget {
  final int roundNumber;
  final CustomInterval initial;

  const _EditExerciseDialog({
    required this.roundNumber,
    required this.initial,
  });

  @override
  State<_EditExerciseDialog> createState() => _EditExerciseDialogState();
}

class _EditExerciseDialogState extends State<_EditExerciseDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _workCtrl;
  late final TextEditingController _restCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initial.name);
    _workCtrl = TextEditingController(text: '${widget.initial.workSeconds}');
    _restCtrl = TextEditingController(text: '${widget.initial.restSeconds}');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _workCtrl.dispose();
    _restCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Раунд ${widget.roundNumber}', 'Round ${widget.roundNumber}'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              maxLength: CustomInterval.maxNameLength,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: s.t('Название', 'Name'),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _workCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: s.t('Работа, сек', 'Work, sec'),
                helperText: '${CustomInterval.minWork}–${CustomInterval.maxWork}',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _restCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: s.t('Отдых, сек', 'Rest, sec'),
                helperText: '${CustomInterval.minRest}–${CustomInterval.maxRest}',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: () {
            final work =
                (int.tryParse(_workCtrl.text) ?? widget.initial.workSeconds)
                    .clamp(CustomInterval.minWork, CustomInterval.maxWork);
            final rest =
                (int.tryParse(_restCtrl.text) ?? widget.initial.restSeconds)
                    .clamp(CustomInterval.minRest, CustomInterval.maxRest);
            Navigator.pop(
              context,
              widget.initial.copyWith(
                name: _nameCtrl.text.trim(),
                workSeconds: work,
                restSeconds: rest,
              ),
            );
          },
          child: Text(s.t('Сохранить', 'Save')),
        ),
      ],
    );
  }
}