import 'package:flutter/material.dart';

import '../services/desktop_shell.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../version.dart';
import 'update_sheet.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(title: const Text('Ajustes')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _section(theme, 'Contacto de confianza'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.support_agent),
                  title: Text(state.hasContact
                      ? state.contactName.isEmpty
                          ? state.contactPhone
                          : state.contactName
                      : 'Añadir contacto'),
                  subtitle: Text(
                    state.hasContact
                        ? state.contactPhone
                        : 'Alguien a quien escribir o llamar con un toque desde el modo SOS.',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => editEmergencyContact(context, state),
                ),
              ),
              if (state.blocker.canRemind) ...[
                const SizedBox(height: 16),
                _section(theme, 'Recordatorios'),
                Card(
                  child: Column(
                    children: [
                      _ReminderTile(
                        emoji: '☀️',
                        title: 'Compromiso de la mañana',
                        minutes: state.morningAt,
                        enabled: state.morningReminder,
                        onToggle: (v) => state.setReminders(morningOn: v),
                        onTime: (m) => state.setReminders(morning: m),
                      ),
                      _ReminderTile(
                        emoji: '🌙',
                        title: 'Revisión de la noche',
                        minutes: state.eveningAt,
                        enabled: state.eveningReminder,
                        onToggle: (v) => state.setReminders(eveningOn: v),
                        onTime: (m) => state.setReminders(evening: m),
                      ),
                      SwitchListTile(
                        secondary: const Text('⚠️', style: TextStyle(fontSize: 22)),
                        title: const Text('Avisos en horas de riesgo'),
                        subtitle: const Text('30 min antes de los momentos en que sueles tener más ganas.'),
                        value: state.riskAlerts,
                        onChanged: (v) => state.setReminders(riskOn: v),
                      ),
                      SwitchListTile(
                        secondary: const Text('💬', style: TextStyle(fontSize: 22)),
                        title: const Text('Mensajes de ánimo'),
                        subtitle: const Text('Una frase o una de tus razones, con las horas que llevas de racha.'),
                        value: state.motivationOn,
                        onChanged: (v) => state.setReminders(motivation: v),
                      ),
                      if (state.motivationOn)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: SegmentedButton<int>(
                            segments: const [
                              ButtonSegment(value: 1, label: Text('1 al día')),
                              ButtonSegment(value: 2, label: Text('2 al día')),
                              ButtonSegment(value: 3, label: Text('3 al día')),
                            ],
                            selected: {state.motivationPerDay},
                            showSelectedIcon: false,
                            onSelectionChanged: (s) => state.setReminders(perDay: s.first),
                          ),
                        ),
                      SwitchListTile(
                        secondary: const Text('🏆', style: TextStyle(fontSize: 22)),
                        title: const Text('Logros de racha'),
                        subtitle: const Text('Te avisa al cumplir 12 horas, 1 día, 1 semana, 1 mes…'),
                        value: state.milestonesOn,
                        onChanged: (v) => state.setReminders(milestones: v),
                      ),
                    ],
                  ),
                ),
              ],
              if (state.blocker.canLock) ...[
                const SizedBox(height: 16),
                _section(theme, 'Privacidad'),
                Card(
                  child: SwitchListTile(
                    secondary: const Icon(Icons.fingerprint),
                    title: Text(
                      state.blocker.isWindows ? 'Bloquear Focus con Windows Hello' : 'Bloquear Focus con huella o PIN',
                    ),
                    subtitle: const Text('Nadie más podrá ver tu racha ni tu historial.'),
                    value: state.appLockEnabled,
                    onChanged: (v) => _toggleLock(context, v),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (DesktopShell.isDesktop) ...[
                _section(theme, 'Windows'),
                const Card(child: _StartupTile()),
                const SizedBox(height: 16),
              ],
              _section(theme, 'Copia de seguridad'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.save_alt),
                      title: const Text('Guardar copia'),
                      subtitle: Text(_lastBackupText()),
                      onTap: state.blocker.canProtect ? () => _saveBackup(context) : null,
                    ),
                    ListTile(
                      leading: const Icon(Icons.restore),
                      title: const Text('Restaurar copia'),
                      subtitle: const Text('Desde un archivo .focus guardado antes.'),
                      onTap: state.blocker.canProtect ? () => _restoreBackup(context) : null,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: Text(
                  'Incluye tu racha, historial, razones, ajustes y también Mi Rutina con sus fotos. '
                  'El archivo va cifrado: no se puede leer ni modificar fuera de Focus. '
                  'Guárdalo en Google Drive o envíatelo para no perder nada si cambias de teléfono.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              if (state.blocker.isSupported || state.blocker.isWindows) ...[
                const SizedBox(height: 16),
                _section(theme, 'Actualizaciones'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.system_update),
                        title: Text(
                          state.update == null ? 'Buscar actualizaciones' : 'Focus ${state.update!.version} disponible',
                        ),
                        subtitle: const Text('Versión instalada: $kAppVersion'),
                        onTap: () => state.update == null
                            ? checkUpdatesManually(context, state)
                            : showUpdateSheet(context, state, state.update!),
                      ),
                      SwitchListTile(
                        secondary: const Icon(Icons.autorenew),
                        title: const Text('Avisarme de versiones nuevas'),
                        subtitle: const Text('Focus revisa GitHub cada 12 horas. No se envía ningún dato tuyo.'),
                        value: state.autoUpdateCheck,
                        onChanged: state.setAutoUpdateCheck,
                      ),
                    ],
                  ),
                ),
              ],
              if (state.blocker.isSupported) ...[
                const SizedBox(height: 16),
                _section(theme, 'Widget'),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.widgets_outlined),
                    title: Text('Tu racha en la pantalla de inicio'),
                    subtitle: Text(
                      'Mantén pulsado un espacio vacío de la pantalla de inicio › Widgets › Focus, '
                      'y arrástralo donde quieras.',
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _section(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Text(text, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
      );

  String _lastBackupText() {
    final last = state.lastBackup;
    if (last == null) return 'Todavía no has guardado ninguna copia.';
    final days = DateTime.now().difference(last).inDays;
    if (days == 0) return 'Última copia: hoy.';
    if (days == 1) return 'Última copia: ayer.';
    return 'Última copia: hace $days días.';
  }

  Future<void> _saveBackup(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final content = await state.exportBackup();
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'focus-copia-${d.year}-${two(d.month)}-${two(d.day)}.focus';
    final ok = await state.blocker.saveBackup(content, name);
    if (ok == null) return; // canceló
    if (ok) await state.markBackupSaved();
    messenger.showSnackBar(
      SnackBar(content: Text(ok ? '💾 Copia guardada' : 'No se pudo guardar la copia. Prueba en otra carpeta.')),
    );
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final content = await state.blocker.openBackup();
    if (content == null) return; // canceló
    final info = content.isEmpty ? null : AppState.inspectBackup(content);
    if (info == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Ese archivo no es una copia válida de Focus.')));
      return;
    }
    if (!context.mounted) return;
    String date(DateTime? t) => t == null ? '?' : '${t.day}/${t.month}/${t.year}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Restaurar esta copia?'),
        content: Text(
          'Copia del ${date(info.created)}, con tu racha desde el ${date(info.streakStart)}'
          '${info.hasRutina ? ' y los datos de Mi Rutina' : ''}.\n\n'
          'Reemplazará los datos actuales de Focus. Tu protección no baja: '
          'las palabras, dominios y apps bloqueadas que ya tienes se mantienen.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restaurar')),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await state.restoreBackup(content);
    messenger.showSnackBar(
      SnackBar(content: Text(ok ? '✅ Copia restaurada' : 'No se pudo restaurar la copia.')),
    );
  }

  Future<void> _toggleLock(BuildContext context, bool enable) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await state.blocker.canAuthenticate()) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            state.blocker.isWindows
                ? 'Primero configura Windows Hello (PIN, huella o rostro) en la configuración de Windows.'
                : 'Primero configura un bloqueo de pantalla (huella, PIN o patrón) en Android.',
          ),
        ),
      );
      return;
    }
    // Pedimos la huella también para desactivar, así nadie más puede quitarlo.
    final ok = await state.blocker
        .authenticate(enable ? 'Confirma para activar el bloqueo' : 'Confirma para quitar el bloqueo');
    if (ok) await state.setAppLock(enable);
  }
}

/// Diálogo para editar el contacto de confianza (se usa también desde el SOS).
Future<void> editEmergencyContact(BuildContext context, AppState state) async {
  final name = TextEditingController(text: state.contactName);
  final phone = TextEditingController(text: state.contactPhone);
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Contacto de confianza'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nombre'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Teléfono con código de país',
              hintText: '+52 55 1234 5678',
              helperText: 'El código de país es necesario para WhatsApp.',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
      ],
    ),
  );
  if (saved == true) await state.setEmergencyContact(name.text, phone.text);
}

/// Recordatorio diario: tocar la fila cambia la hora; el interruptor lo activa.
class _ReminderTile extends StatelessWidget {
  const _ReminderTile({
    required this.emoji,
    required this.title,
    required this.minutes,
    required this.enabled,
    required this.onToggle,
    required this.onTime,
  });

  final String emoji;
  final String title;
  final int minutes;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onTime;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Text(emoji, style: const TextStyle(fontSize: 22)),
      title: Text(title),
      subtitle: Text('Cada día a las ${formatMinutes(minutes)} · toca para cambiar la hora'),
      trailing: Switch(value: enabled, onChanged: onToggle),
      onTap: () async {
        final t = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
        );
        if (t != null) onTime(t.hour * 60 + t.minute);
      },
    );
  }
}

/// Windows: iniciar Focus con el sistema (en la bandeja, sin abrir la ventana).
class _StartupTile extends StatefulWidget {
  const _StartupTile();

  @override
  State<_StartupTile> createState() => _StartupTileState();
}

class _StartupTileState extends State<_StartupTile> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    DesktopShell.instance.isLaunchAtStartup().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: const Icon(Icons.power_settings_new),
      title: const Text('Iniciar con Windows'),
      subtitle: const Text('Focus espera en la bandeja, junto al reloj, para tus recordatorios y el SOS.'),
      value: _enabled ?? false,
      onChanged: _enabled == null
          ? null
          : (v) async {
              setState(() => _enabled = v);
              await DesktopShell.instance.setLaunchAtStartup(v);
            },
    );
  }
}
