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
    final total = IntervalPhase.build(
      circuit,
      clampedLaps,
    ).fold<int>(0, (sum, p) => sum + p.seconds);

    String localizeDefaultName(String raw) {
      if (!s.isEn) return raw;
      final match = RegExp(r'^Упражнение\s+(\d+)$').firstMatch(raw.trim());
      if (match != null) return 'Exercise ${match.group(1)}';
      return raw;
    }

    return [
      const SizedBox(height: 12),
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
      if (circuit.length < 20)
        OutlinedButton.icon(
          onPressed: () async {
            const maxFreeExercises = 3;
            final hasProAccess = ref.read(hasProAccessProvider);
            if (!hasProAccess && circuit.length >= maxFreeExercises) {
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
          label: Text((!ref.read(hasProAccessProvider) && circuit.length >= 3) ? s.t('Добавить упражнение (PRO)', 'Add exercise (PRO)') : s.t('Добавить упражнение', 'Add exercise')),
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