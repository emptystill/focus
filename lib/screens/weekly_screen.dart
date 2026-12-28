import 'package:flutter/material.dart';

import '../data/milestones.dart';
import '../state/app_state.dart';
import '../state/insights.dart';
import '../state/steps.dart';
import '../state/weekly.dart';
import '../theme.dart';
import 'steps_screen.dart';

const _months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _letters = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

String _range(DateTime from, DateTime to) {
  final last = to.subtract(const Duration(days: 1));
  return from.month == last.month
      ? '${from.day} – ${last.day} ${_months[last.month - 1]}'
      : '${from.day} ${_months[from.month - 1]} – ${last.day} ${_months[last.month - 1]}';
}

String _minutes(int m) {
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

/// Resumen de la semana (lunes a domingo), comparado con la anterior.
class WeeklyScreen extends StatelessWidget {
  const WeeklyScreen({super.key, required this.state});

  final AppState state;

  int _steps(DateTime from, DateTime to) {
    var total = 0;
    for (var d = from; d.isBefore(to); d = DateTime(d.year, d.month, d.day + 1)) {
      total += state.steps.on(d);
    }
    return total;
  }

  Widget _stepsTile(WeeklySummary s) {
    final stride = state.steps.stride(state.body);
    final week = _steps(s.from, s.to);
    final before = _steps(s.from.subtract(const Duration(days: 7)), s.from);
    return _Tile(
      emoji: '👣',
      label: 'Pasos · ${formatKm(StepsController.km(week, stride))}',
      value: formatSteps(week),
      before: formatSteps(before),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = state.weekly;
    final w = s.week;
    final p = s.previous;
    final windows = state.blocker.isWindows;

    final tiles = <Widget>[
      _Tile(emoji: '💪', label: 'Tentaciones superadas', value: '${w.urges}', before: '${p.urges}'),
      _Tile(emoji: '🌱', label: 'Recaídas', value: '${w.relapses}', before: '${p.relapses}'),
      _Tile(emoji: '☀️', label: 'Días con compromiso', value: '${w.committedDays}/7', before: '${p.committedDays}/7'),
      _Tile(emoji: '🌙', label: 'Revisiones del día', value: '${w.reviewedDays}/7', before: '${p.reviewedDays}/7'),
      if (w.avgMood != null || p.avgMood != null)
        _Tile(
          emoji: '🙂',
          label: 'Ánimo medio',
          value: w.avgMood == null ? '—' : '${w.avgMood!.toStringAsFixed(1)}/5',
          before: p.avgMood == null ? '—' : '${p.avgMood!.toStringAsFixed(1)}/5',
        ),
      if (windows || w.focusMinutes > 0 || p.focusMinutes > 0)
        _Tile(emoji: '🎯', label: 'Concentración', value: _minutes(w.focusMinutes), before: _minutes(p.focusMinutes)),
      if ((state.body?.hasProfile ?? false) || w.workouts > 0)
        _Tile(emoji: '🏋️', label: 'Días de entreno', value: '${w.workouts}', before: '${p.workouts}'),
      if (state.steps.ready) _stepsTile(s),
      if (w.blocks > 0 || p.blocks > 0)
        _Tile(emoji: '🛡️', label: 'Bloqueos', value: '${w.blocks}', before: '${p.blocks}'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Tu semana')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text(_range(s.from, s.to),
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(streakTitle(s.streak), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          _DayStrip(days: s.days),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(s.message, style: theme.textTheme.bodyLarge),
            ),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.45,
            children: tiles,
          ),
          if (s.topTrigger != null) ...[
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                leading: Text(triggerEmoji(s.topTrigger!), style: const TextStyle(fontSize: 26)),
                title: Text('Tu detonante de la semana: ${s.topTrigger!.toLowerCase()}'),
                subtitle: const Text('Piensa qué harás la próxima vez que aparezca: tener un plan lo hace más fácil.'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Se compara con la semana anterior. La semana va de lunes a domingo.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Los 7 días: verde = sin recaídas, punto = hizo su compromiso o revisión.
class _DayStrip extends StatelessWidget {
  const _DayStrip({required this.days});

  final List<WeekDay> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < days.length; i++)
          Semantics(
            label: '${kWeekdayShort[i]}: ${days[i].future ? 'por llegar' : days[i].clean ? 'sin recaídas' : 'con recaída'}'
                '${days[i].checkIn ? ', con revisión' : ''}',
            excludeSemantics: true,
            child: Column(
              children: [
                Text(_letters[i], style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 6),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: days[i].future
                        ? null
                        : days[i].clean
                            ? kSuccess.withValues(alpha: 0.18)
                            : scheme.errorContainer,
                    border: days[i].future ? Border.all(color: scheme.outlineVariant) : null,
                  ),
                  alignment: Alignment.center,
                  child: days[i].future
                      ? null
                      : Icon(
                          days[i].clean ? Icons.check : Icons.refresh,
                          size: 18,
                          color: days[i].clean ? kSuccess : scheme.onErrorContainer,
                        ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: days[i].checkIn ? scheme.primary : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.emoji, required this.label, required this.value, required this.before});

  final String emoji;
  final String label;
  final String value;
  final String before;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('$emoji $value', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Text('Semana pasada: $before',
                style: theme.textTheme.labelSmall?.copyWith(color: muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}
