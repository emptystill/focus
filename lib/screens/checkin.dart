import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../state/insights.dart';

/// Tarjeta de la pantalla de inicio: compromiso de la mañana o repaso de la noche.
class CheckInCard extends StatelessWidget {
  const CheckInCard({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = state.today;
    final evening = state.now.hour >= 17;

    final (String icon, String title, String subtitle, VoidCallback? action, String? actionLabel) =
        switch ((evening, today.committed, today.reviewed)) {
      (true, _, false) => (
          '🌙',
          '¿Cómo te fue hoy?',
          'Tu revisión del día: 30 segundos.',
          () => showEveningCheckIn(context, state),
          'Hacer revisión',
        ),
      (true, _, true) => (
          '✅',
          'Revisión hecha',
          'Ánimo ${today.mood}/5 · Energía ${today.energy}/5 · Ganas ${today.urges}/5. ¡Descansa!',
          null,
          null,
        ),
      (false, false, _) => (
          '☀️',
          'Tu compromiso de hoy',
          'Empieza el día eligiendo tu libertad.',
          () => showMorningCheckIn(context, state),
          'Me comprometo',
        ),
      (false, true, _) => (
          '✅',
          'Te comprometiste hoy',
          today.plan.isEmpty ? '¡Vamos! Un día a la vez.' : 'Tu plan: ${today.plan}',
          null,
          null,
        ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(subtitle, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 8),
              FilledButton.tonal(onPressed: action, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> showMorningCheckIn(BuildContext context, AppState state) async {
  final plan = TextEditingController(text: state.today.plan);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('☀️ Mi compromiso de hoy'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hoy elijo mi libertad. Solo por hoy, no voy a ver contenido explícito.',
            style: TextStyle(fontSize: 16, height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: plan,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Si siento ganas, voy a… (opcional)',
              hintText: 'Salir a caminar, llamar a alguien, hacer ejercicio…',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ahora no')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Me comprometo')),
      ],
    ),
  );
  if (ok == true) {
    await state.commitToday(plan.text);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Compromiso hecho. Un día a la vez. 💪')),
      );
    }
  }
}

Future<void> showEveningCheckIn(BuildContext context, AppState state) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _EveningSheet(state: state),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Revisión guardada. Mañana, otro día más. 🌙')),
    );
  }
}

class _EveningSheet extends StatefulWidget {
  const _EveningSheet({required this.state});

  final AppState state;

  @override
  State<_EveningSheet> createState() => _EveningSheetState();
}

class _EveningSheetState extends State<_EveningSheet> {
  late double _mood = (widget.state.today.mood ?? 3).toDouble();
  late double _energy = (widget.state.today.energy ?? 3).toDouble();
  late double _urges = (widget.state.today.urges ?? 1).toDouble();
  late final _note = TextEditingController(text: widget.state.today.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('🌙 ¿Cómo te fue hoy?', style: theme.textTheme.titleLarge),
            if (widget.state.body?.hasProfile ?? false) ...[
              const SizedBox(height: 8),
              Text(_bodyLine(), style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 16),
            _slider('Ánimo', '😞', '😄', _mood, (v) => setState(() => _mood = v)),
            _slider('Energía', '🪫', '⚡', _energy, (v) => setState(() => _energy = v)),
            _slider('Ganas / tentación', '😌', '🔥', _urges, (v) => setState(() => _urges = v)),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: '¿Algo que quieras recordar de hoy? (opcional)'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                await widget.state.reviewToday(
                  mood: _mood.round(),
                  energy: _energy.round(),
                  urges: _urges.round(),
                  note: _note.text,
                );
                if (context.mounted) Navigator.pop(context, true);
              },
              child: const Text('Guardar revisión'),
            ),
          ],
        ),
      ),
    );
  }

  String _bodyLine() {
    final b = widget.state.body!;
    final now = widget.state.now;
    final (water, protein) = b.intakeOn(now);
    final trained = b.trainedOn(now) ? '💪 Hoy entrenaste' : '😴 Hoy no entrenaste';
    return '$trained · 💧 ${(water / 1000).toStringAsFixed(1)} L de agua · 🍗 $protein g de proteína';
  }

  Widget _slider(String label, String low, String high, double value, ValueChanged<double> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${value.round()}/5'),
        Row(
          children: [
            Text(low, style: const TextStyle(fontSize: 20)),
            Expanded(
              child: Slider(value: value, min: 1, max: 5, divisions: 4, onChanged: onChanged),
            ),
            Text(high, style: const TextStyle(fontSize: 20)),
          ],
        ),
      ],
    );
  }
}

/// Pregunta qué provocó una tentación o recaída. Devuelve null si se omite.
Future<List<String>?> pickTriggers(BuildContext context, {required String title}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _TriggerPicker(title: title),
  );
}

class _TriggerPicker extends StatefulWidget {
  const _TriggerPicker({required this.title});

  final String title;

  @override
  State<_TriggerPicker> createState() => _TriggerPickerState();
}

class _TriggerPickerState extends State<_TriggerPicker> {
  final Set<String> _selected = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Conocer tus detonantes es la mejor forma de adelantarte a ellos.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (emoji, name) in kTriggers)
                FilterChip(
                  label: Text('$emoji $name'),
                  selected: _selected.contains(name),
                  onSelected: (v) => setState(() => v ? _selected.add(name) : _selected.remove(name)),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Omitir')),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(context, _selected.toList()),
                child: const Text('Guardar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
