import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../state/insights.dart';
import '../utils/format.dart';
import '../widgets/bar_chart.dart';
import 'weekly_screen.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text('Tu progreso', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.6,
            children: [
              _Stat(icon: Icons.local_fire_department, label: 'Racha actual', value: daysLabel(state.streakDays)),
              _Stat(icon: Icons.emoji_events, label: 'Mejor racha', value: daysLabel(state.bestStreakDays)),
              _Stat(icon: Icons.bolt, label: 'Tentaciones superadas', value: '${state.urgesDefeated}'),
              _Stat(icon: Icons.block, label: 'Bloqueos', value: '${state.status.blockedCount}'),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Text('📊', style: TextStyle(fontSize: 24)),
              title: const Text('Resumen de la semana'),
              subtitle: const Text('Tu racha, tentaciones superadas y revisiones, comparadas con la semana pasada.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => WeeklyScreen(state: state))),
            ),
          ),
          const SizedBox(height: 24),
          Text('Hitos', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in kMilestones)
                Chip(
                  avatar: Icon(
                    state.bestStreakDays >= m ? Icons.star : Icons.star_border,
                    size: 18,
                    color: state.bestStreakDays >= m ? Colors.amber : scheme.onSurfaceVariant,
                  ),
                  label: Text(daysLabel(m)),
                  backgroundColor: state.streakDays >= m ? scheme.primaryContainer : null,
                ),
            ],
          ),
          const SizedBox(height: 24),
          _Patterns(state: state),
          const SizedBox(height: 24),
          Text('Historial de recaídas', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          if (state.relapses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Sin recaídas registradas. Si alguna vez ocurre, anota qué la provocó: '
                'conocer tus detonantes es la mejor forma de evitarlos.',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            )
          else
            for (final r in state.relapses)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.restart_alt),
                title: Text('${formatDate(r.date)} · racha de ${daysLabel(r.streakDays)}'),
                subtitle: (r.note == null && r.triggers.isEmpty)
                    ? null
                    : Text([
                        if (r.triggers.isNotEmpty) r.triggers.map((t) => '${triggerEmoji(t)} $t').join(' · '),
                        if (r.note != null) r.note!,
                      ].join('\n')),
              ),
        ],
      ),
    );
  }
}

class _Patterns extends StatelessWidget {
  const _Patterns({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final ins = state.insights;
    final reviews = state.recentReviews(7);

    if (!ins.hasEnoughData) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tus patrones', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Cuando tengas unos cuantos momentos registrados (tentaciones superadas, bloqueos o '
            'recaídas), aquí verás a qué horas y qué días te cuesta más, y qué los provoca.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
      );
    }

    final risk = ins.riskSlots(max: 1);
    final topTrigger = ins.topTriggers.isEmpty ? null : ins.topTriggers.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tus patrones', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Basado en ${ins.total} momentos: tentaciones superadas, bloqueos y recaídas.',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        const SizedBox(height: 10),
        if (risk.isNotEmpty || topTrigger != null || (ins.trainingEffect ?? 0) >= 0.15)
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (risk.isNotEmpty)
                    Text('⏰ Tu momento más difícil: ${risk.first.label.toLowerCase()}.'),
                  if (risk.isNotEmpty && topTrigger != null) const SizedBox(height: 6),
                  if (topTrigger != null)
                    Text('${triggerEmoji(topTrigger.$1)} Tu detonante más frecuente: ${topTrigger.$1.toLowerCase()}.'),
                  if (ins.trainingEffect != null && ins.trainingEffect! >= 0.15) ...[
                    const SizedBox(height: 6),
                    Text('💪 Los días que entrenas tienes un ${(ins.trainingEffect! * 100).round()} % menos de momentos difíciles.'),
                  ],
                  if (risk.isNotEmpty && state.riskAlerts) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Te avisaremos 30 minutos antes para que tengas un plan.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        _chartCard(
          theme,
          'Por hora del día',
          SimpleBarChart(values: ins.byBlock, labels: kBlockLabels, unit: 'momentos'),
        ),
        const SizedBox(height: 8),
        _chartCard(
          theme,
          'Por día de la semana',
          SimpleBarChart(values: ins.byWeekday, labels: kWeekdayShort, unit: 'momentos'),
        ),
        if (ins.topTriggers.isNotEmpty) ...[
          const SizedBox(height: 8),
          _chartCard(
            theme,
            'Detonantes más frecuentes',
            Column(
              children: [
                for (final (name, count) in ins.topTriggers.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(width: 150, child: Text('${triggerEmoji(name)} $name', overflow: TextOverflow.ellipsis)),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, c) => Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                height: 10,
                                width: c.maxWidth * count / ins.topTriggers.first.$2,
                                decoration: const BoxDecoration(
                                  color: kBarColor,
                                  borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 28, child: Text('$count', textAlign: TextAlign.right)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (reviews.isNotEmpty) ...[
          const SizedBox(height: 8),
          _chartCard(
            theme,
            'Últimos 7 días (${reviews.length} revisiones)',
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _avg(theme, 'Ánimo', reviews.map((r) => r.mood ?? 0)),
                _avg(theme, 'Energía', reviews.map((r) => r.energy ?? 0)),
                _avg(theme, 'Ganas', reviews.map((r) => r.urges ?? 0)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _chartCard(ThemeData theme, String title, Widget child) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      );

  Widget _avg(ThemeData theme, String label, Iterable<int> values) {
    final avg = values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;
    return Column(
      children: [
        Text(avg.toStringAsFixed(1), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        Text('$label /5', style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(label, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}
