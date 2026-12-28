import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../utils/format.dart';

/// Bloqueo de apps concretas, siempre o sólo en el horario nocturno.
class AppBlockScreen extends StatelessWidget {
  const AppBlockScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final theme = Theme.of(context);
        final apps = state.blockedApps.values.toList()..sort((a, b) => a.label.compareTo(b.label));
        return Scaffold(
          appBar: AppBar(title: const Text('Bloqueo de apps')),
          floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('Añadir app'),
            onPressed: () => _pickApp(context),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              if (state.blocker.isSupported && !state.status.guardEnabled)
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: const ListTile(
                    leading: Icon(Icons.warning_amber),
                    title: Text('Activa el escudo avanzado'),
                    subtitle: Text('Sin él, el bloqueo de apps no funciona. Actívalo en la pestaña Protección.'),
                  ),
                ),
              if (state.blocker.isWindows)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Cómo funciona en el PC'),
                    subtitle: Text(
                      state.status.isActive
                          ? 'Si abres una app bloqueada, Focus Guard la cierra en unos segundos y te avisa.'
                          : 'Funciona solo con la protección activa (pestaña Protección).',
                    ),
                  ),
                ),
              if (state.sleep.settings.enabled)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.bedtime_outlined),
                    title: Text('Horario nocturno'),
                    subtitle: Text('Usa tu horario de Sueño (Inicio › Sueño).\n'
                        'Las apps marcadas "Solo de noche" se bloquean en ese horario.'),
                    isThreeLine: true,
                  ),
                )
              else
              Card(
                child: ListTile(
                  leading: const Icon(Icons.bedtime_outlined),
                  title: const Text('Horario nocturno'),
                  subtitle: Text(
                    '${formatMinutes(state.nightStart)} – ${formatMinutes(state.nightEnd)}\n'
                    'Las apps marcadas "Solo de noche" se bloquean en este horario.',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editSchedule(context),
                ),
              ),
              const SizedBox(height: 12),
              if (apps.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Añade las apps que te hacen caer: redes sociales, navegadores alternativos, '
                    'apps de citas… Puedes bloquearlas siempre o solo de noche.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              for (final app in apps)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.block, size: 20),
                            const SizedBox(width: 10),
                            Expanded(child: Text(app.label, style: theme.textTheme.titleMedium)),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => _confirmRemove(context, app),
                            ),
                          ],
                        ),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: false, label: Text('Siempre'), icon: Icon(Icons.lock)),
                            ButtonSegment(value: true, label: Text('Solo de noche'), icon: Icon(Icons.bedtime)),
                          ],
                          selected: {app.nightOnly},
                          onSelectionChanged: (s) =>
                              state.setBlockedApp(app.package, app.label, nightOnly: s.first),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editSchedule(BuildContext context) async {
    final start = await showTimePicker(
      context: context,
      helpText: 'Inicio del horario nocturno',
      initialTime: TimeOfDay(hour: state.nightStart ~/ 60, minute: state.nightStart % 60),
    );
    if (start == null || !context.mounted) return;
    final end = await showTimePicker(
      context: context,
      helpText: 'Fin del horario nocturno',
      initialTime: TimeOfDay(hour: state.nightEnd ~/ 60, minute: state.nightEnd % 60),
    );
    if (end == null) return;
    await state.setNightSchedule(start.hour * 60 + start.minute, end.hour * 60 + end.minute);
  }

  Future<void> _confirmRemove(BuildContext context, BlockedApp app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Desbloquear ${app.label}?'),
        content: const Text('Si la bloqueaste es porque te afectaba. ¿Seguro?'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Mantener bloqueada')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Desbloquear')),
        ],
      ),
    );
    if (ok == true) await state.removeBlockedApp(app.package);
  }

  Future<void> _pickApp(BuildContext context) async {
    final apps = await state.blocker.getLaunchableApps();
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AppPicker(
        apps: apps.where((a) => !state.blockedApps.containsKey(a.$1)).toList(),
      ),
    );
    if (picked != null) await state.setBlockedApp(picked.$1, picked.$2, nightOnly: false);
  }
}

class AppPicker extends StatefulWidget {
  const AppPicker({super.key, required this.apps});

  final List<(String, String)> apps;

  @override
  State<AppPicker> createState() => AppPickerState();
}

class AppPickerState extends State<AppPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final filtered = widget.apps.where((a) => a.$2.toLowerCase().contains(q)).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar app'),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: filtered.length,
              itemBuilder: (context, i) {
                final app = filtered[i];
                return ListTile(
                  leading: const Icon(Icons.apps),
                  title: Text(app.$2),
                  subtitle: Text(app.$1, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(context, app),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
