import 'dart:async';

import 'package:flutter/material.dart';

import '../data/focus_presets.dart';
import '../services/desktop_shell.dart';
import '../services/windows_protection.dart';
import '../state/app_state.dart';
import '../state/focus_controller.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'app_block_screen.dart';

/// Modo concentración (Windows): bloquea distracciones solo mientras trabajas.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, required this.state});

  final AppState state;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  FocusController get focus => widget.state.focus;
  WindowsGuardStatus? _guard;
  Timer? _guardTimer;
  bool _installing = false;

  // Configuración de la próxima sesión.
  late FocusMode _mode = focus.lastMode;
  late int _minutes = focus.lastMinutes;
  late int _cycles = focus.lastCycles;
  late bool _strict = focus.lastStrict;

  /// Android: nombre del tono de la alarma.
  String? _soundTitle;

  @override
  void initState() {
    super.initState();
    if (_android) {
      widget.state.blocker.alarmSoundTitle().then((t) {
        if (mounted) setState(() => _soundTitle = t);
      });
    }
    _refreshGuard();
    _guardTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refreshGuard());
  }

  @override
  void dispose() {
    _guardTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshGuard() async {
    if (!widget.state.blocker.isWindows) return;
    final s = await widget.state.blocker.windows.status();
    if (mounted) setState(() => _guard = s);
  }

  bool get _android => widget.state.blocker.isSupported;

  /// Windows: Focus Guard al día. Android: el escudo de accesibilidad activado
  /// (bloquea las apps; los sitios los bloquea la VPN de la protección).
  bool get _guardReady => _android
      ? widget.state.status.guardEnabled
      : _guard != null && _guard!.installed && _guard!.fresh && _guard!.version >= 5 && _guard!.writable;


  Future<void> _installGuard() async {
    setState(() => _installing = true);
    await widget.state.blocker.windows.update();
    await _refreshGuard();
    if (mounted) setState(() => _installing = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // En Android el estado del escudo llega con el de la protección (AppState).
      listenable: Listenable.merge([focus, widget.state]),
      builder: (context, _) => SafeArea(
        child: ListView(
          key: ValueKey(focus.active), // al empezar o terminar, vuelve arriba
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: focus.active ? _activeView(context) : _setupView(context),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- guardián

  Widget? _androidCard(ThemeData theme) {
    final s = widget.state.status;
    if (!s.guardEnabled) {
      return Card(
        color: theme.colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Para bloquear apps y juegos durante la sesión, activa el escudo avanzado de Focus '
                  '(Ajustes › Accesibilidad). Es el mismo de la protección.'),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.accessibility_new),
                label: const Text('Activar el escudo'),
                onPressed: () => widget.state.blocker.openAccessibilitySettings(),
              ),
            ],
          ),
        ),
      );
    }
    if (!s.isActive) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('La protección está apagada'),
          subtitle: const Text('Las apps se bloquearán, pero los sitios en el navegador solo se frenan en Chrome, '
              'Brave, Edge, Firefox y otros navegadores conocidos. Con la protección activa se bloquean en todo el teléfono.'),
        ),
      );
    }
    return null;
  }

  Widget? _guardCard(ThemeData theme) {
    if (_android) return _androidCard(theme);
    final g = _guard;
    if (g == null || _guardReady) return null;
    final String text;
    final String button;
    if (!g.installed || !g.fresh) {
      text = 'Para bloquear sitios y apps durante la sesión, Focus necesita su guardián '
          '(el mismo de la protección). Se instala una vez con permiso de administrador.';
      button = 'Instalar Focus Guard';
    } else if (!g.writable) {
      text = 'Focus Guard necesita una reparación: no está recibiendo las órdenes de la app, '
          'así que las sesiones no bloquean nada.';
      button = 'Reparar Focus Guard';
    } else {
      text = 'El modo concentración necesita la versión nueva de Focus Guard.';
      button = 'Actualizar Focus Guard';
    }
    return Card(
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: _installing
                  ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.admin_panel_settings),
              label: Text(button),
              onPressed: _installing ? null : _installGuard,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- configurar

  List<Widget> _setupView(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final list = focus.blockList;
    final result = focus.lastResult;
    final guardCard = _guardCard(theme);

    return [
      Text('Concentración', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text('Bloquea las distracciones solo mientras trabajas, dibujas o estudias.', style: muted),
      const SizedBox(height: 16),
      if (result != null) ...[
        Card(
          color: theme.colorScheme.primaryContainer,
          child: ListTile(
            leading: Text(result.completed ? '🎉' : '👍', style: const TextStyle(fontSize: 26)),
            title: Text(result.completed ? '¡Sesión completada!' : 'Sesión terminada'),
            subtitle: Text('${_mins(result.minutes)} de concentración. ¡Bien hecho!'),
          ),
        ),
        const SizedBox(height: 8),
      ],
      Row(
        children: [
          Expanded(child: _stat(theme, 'Hoy', _mins(focus.todayMinutes))),
          const SizedBox(width: 12),
          Expanded(child: _stat(theme, 'Últimos 7 días', _mins(focus.weekMinutes))),
        ],
      ),
      const SizedBox(height: 16),
      if (guardCard != null) guardCard,
      if (guardCard != null) const SizedBox(height: 16),
      _label(theme, 'Duración'),
      SegmentedButton<FocusMode>(
        segments: const [
          ButtonSegment(value: FocusMode.timer, label: Text('Tiempo'), icon: Icon(Icons.timer_outlined)),
          ButtonSegment(value: FocusMode.pomodoro, label: Text('Pomodoro'), icon: Icon(Icons.repeat)),
          ButtonSegment(value: FocusMode.open, label: Text('Sin límite'), icon: Icon(Icons.all_inclusive)),
        ],
        selected: {_mode},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => _mode = s.first),
      ),
      const SizedBox(height: 12),
      ..._durationOptions(theme, muted),
      const SizedBox(height: 8),
      Card(
        child: SwitchListTile(
          secondary: const Icon(Icons.lock_clock),
          title: const Text('Sesión estricta'),
          subtitle: Text(
            _mode == FocusMode.open
                ? 'No disponible sin límite de tiempo.'
                : 'No se puede terminar antes. Puedes pausar por una emergencia (máx. 30 min); '
                    'ese tiempo se suma al final.',
          ),
          value: _strict && _mode != FocusMode.open,
          onChanged: _mode == FocusMode.open ? null : (v) => setState(() => _strict = v),
        ),
      ),
      if (DesktopShell.isDesktop)
        Card(
          child: SwitchListTile(
            secondary: const Icon(Icons.picture_in_picture_alt),
            title: const Text('Temporizador flotante'),
            subtitle: const Text('Al empezar, Focus se vuelve una ventanita con el tiempo, siempre visible. '
                'Puedes moverla a donde quieras.'),
            value: focus.miniOnStart,
            onChanged: focus.setMiniOnStart,
          ),
        ),
      Card(
        child: SwitchListTile(
          secondary: const Icon(Icons.alarm),
          title: const Text('Alarma al terminar'),
          subtitle: const Text('Suena la alarma cuando se acaba el tiempo, hasta que la detengas. '
              'En Pomodoro, los descansos avisan con un sonido normal.'),
          value: focus.alarmOnEnd,
          onChanged: focus.setAlarmOnEnd,
        ),
      ),
      if (focus.alarmOnEnd && (_android || widget.state.blocker.isWindows))
        Card(
          child: ListTile(
            leading: const Icon(Icons.music_note_outlined),
            title: const Text('Sonido de la alarma'),
            subtitle: Text(_android ? (_soundTitle ?? 'Alarma del teléfono') : 'Alarma ${focus.windowsAlarmSound} de Windows'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickSound,
          ),
        ),
      const SizedBox(height: 16),
      _label(theme, 'Qué bloquear'),
      Card(
        child: Column(
          children: [
            for (final g in kFocusGroups)
              SwitchListTile(
                secondary: Text(g.emoji, style: const TextStyle(fontSize: 22)),
                title: Text(g.title),
                subtitle: Text(g.subtitle),
                value: focus.groups.contains(g.id),
                onChanged: (v) => focus.setGroup(g.id, v),
              ),
            ListTile(
              leading: const Icon(Icons.playlist_add),
              title: const Text('Tus sitios y apps'),
              subtitle: Text(_customSummary()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _editCustom(context),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Se bloquearán ${list.domains.length} sitios y ${list.apps.length} apps'
        '${list.paths.isEmpty ? '' : ', además de tus juegos instalados'}. '
        'Para cambiar qué se bloquea, hazlo antes de empezar.',
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        icon: const Icon(Icons.play_arrow),
        label: const Text('Empezar'),
        onPressed: _guardReady ? _start : null,
      ),
    ];
  }

  List<Widget> _durationOptions(ThemeData theme, TextStyle? muted) {
    switch (_mode) {
      case FocusMode.timer:
        const presets = [25, 50, 90, 120];
        final custom = !presets.contains(_minutes);
        return [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in presets)
                ChoiceChip(
                  label: Text(_mins(m)),
                  selected: _minutes == m,
                  onSelected: (_) => setState(() => _minutes = m),
                ),
              ChoiceChip(
                label: Text(custom ? _mins(_minutes) : 'Otro…'),
                selected: custom,
                onSelected: (_) => _pickMinutes(context),
              ),
            ],
          ),
        ];
      case FocusMode.pomodoro:
        final total = _cycles * 25 + (_cycles - 1) * 5 + ((_cycles - 1) ~/ 4) * 10;
        return [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in const [2, 3, 4, 6, 8])
                ChoiceChip(
                  label: Text('$c bloques'),
                  selected: _cycles == c,
                  onSelected: (_) => setState(() => _cycles = c),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Bloques de 25 min con descansos de 5 (15 cada cuatro). Total: ${_mins(total)}.', style: muted),
        ];
      case FocusMode.open:
        return [Text('Dura hasta que la termines tú. Ideal cuando no sabes cuánto te tomará.', style: muted)];
    }
  }

  Future<void> _pickMinutes(BuildContext context) async {
    var value = _minutes.toDouble().clamp(10, 240).toDouble();
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Duración'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_mins(value.round()), style: Theme.of(ctx).textTheme.headlineSmall),
              Slider(
                value: value,
                min: 10,
                max: 240,
                divisions: 46,
                onChanged: (v) => setLocal(() => value = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, value.round()), child: const Text('Listo')),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _minutes = picked);
  }

  Future<void> _start() async {
    final strict = _strict && _mode != FocusMode.open;
    if (strict) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Sesión estricta'),
          content: const Text(
            'No podrás terminarla antes de tiempo. Si surge una emergencia puedes pausar hasta 30 min '
            'cada vez, y ese tiempo se suma al final. ¿Empezar?',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Empezar')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await focus.start(mode: _mode, minutes: _minutes, cycles: _cycles, strict: strict);
    if (focus.miniOnStart) await DesktopShell.instance.showMini();
  }

  Future<void> _pickSound() async {
    if (_android) {
      final title = await widget.state.blocker.pickAlarmSound();
      if (title != null && mounted) setState(() => _soundTitle = title);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => ListenableBuilder(
        listenable: focus,
        builder: (context, _) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.75,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text('Toca ▶ para escucharla. Windows solo permite sus propias alarmas.'),
                ),
                for (var n = 1; n <= 10; n++)
                  ListTile(
                    leading: Icon(
                      focus.windowsAlarmSound == n ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                      color: focus.windowsAlarmSound == n ? Theme.of(context).colorScheme.primary : null,
                    ),
                    title: Text('Alarma $n'),
                    trailing: IconButton(
                      icon: const Icon(Icons.play_arrow),
                      tooltip: 'Escuchar',
                      onPressed: () => widget.state.blocker.previewWindowsAlarm(n),
                    ),
                    onTap: () => focus.setWindowsAlarmSound(n),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _customSummary() {
    final d = focus.customDomains.length;
    final a = focus.customApps.length;
    if (d == 0 && a == 0) return 'Añade otros sitios o apps que te distraen.';
    return '$d ${d == 1 ? 'sitio' : 'sitios'} · $a ${a == 1 ? 'app' : 'apps'}';
  }

  Future<void> _editCustom(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _CustomEditor(state: widget.state),
      );

  // ---------------------------------------------------------------- en curso

  List<Widget> _activeView(BuildContext context) {
    final theme = Theme.of(context);
    final s = focus.session!;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final remaining = focus.remaining;
    final length = focus.phaseLength;
    final paused = focus.paused;
    final onBreak = focus.onBreak;
    final end = focus.sessionEnd;
    final applied = _guard?.focusId != null || onBreak || paused;

    final String title;
    final Color color;
    if (paused) {
      title = 'En pausa';
      color = Colors.amber;
    } else if (onBreak) {
      title = 'Descanso';
      color = kSuccess;
    } else {
      title = 'Concentración';
      color = theme.colorScheme.primary;
    }
    final progress = (remaining == null || length == null || length.inSeconds <= 0)
        ? null
        : (1 - remaining.inSeconds / length.inSeconds).clamp(0.0, 1.0).toDouble();
    final big = remaining != null ? formatCountdown(remaining) : formatCountdown(focus.elapsedFocus);

    return [
      Row(
        children: [
          Expanded(
            child: Text(title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (s.strict)
            Chip(
              avatar: const Icon(Icons.lock_clock, size: 18),
              label: const Text('Estricta'),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
      if (s.mode == FocusMode.pomodoro)
        Text('Bloque ${focus.workBlock} de ${s.workBlocks}', style: muted),
      const SizedBox(height: 24),
      Center(
        child: SizedBox.square(
          dimension: 220,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: progress ?? (remaining == null ? null : 0),
                strokeWidth: 10,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: color.withValues(alpha: 0.15),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(big, style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text(remaining != null ? 'restante' : 'enfocado', style: muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      if (paused)
        Text(
          focus.pauseLeft == null
              ? 'Los bloqueos están en pausa hasta que la reanudes.'
              : 'Los bloqueos vuelven en ${formatCountdown(focus.pauseLeft!)}.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        )
      else if (onBreak)
        Text('Levántate, estírate, toma agua. Los bloqueos vuelven al terminar el descanso.',
            textAlign: TextAlign.center, style: theme.textTheme.bodyLarge)
      else if (_android && !widget.state.status.guardEnabled)
        Text(
          '⚠️ El escudo avanzado está apagado: las apps no se están bloqueando. Actívalo en Ajustes › Accesibilidad.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error),
        )
      else if (!_android && (focus.guardWriteFailed || (_guard != null && !_guardReady)))
        Text(
          '⚠️ Focus Guard no está recibiendo la sesión: no se está bloqueando nada. '
          'Abre Protección › Actualizar Focus Guard.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error),
        )
      else
        Text(
          _android
              ? 'Bloqueando ${s.domains.length} sitios, ${s.packages.length} apps'
                  '${s.games ? ' y tus juegos' : ''}. Sigue aunque cierres Focus.'
              : applied
                  ? 'Bloqueando ${s.domains.length} sitios, ${s.apps.length} apps'
                      '${s.paths.isEmpty ? '' : ' y tus juegos'}.'
                  : 'Aplicando los bloqueos…',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
      if (end != null) ...[
        const SizedBox(height: 4),
        Text('La sesión termina a las ${two(end.hour)}:${two(end.minute)}',
            textAlign: TextAlign.center, style: muted),
      ],
      if (s.allow.contains('music.youtube.com') && !onBreak && !paused) ...[
        const SizedBox(height: 4),
        Text('🎵 YouTube Music sigue disponible.', textAlign: TextAlign.center, style: muted),
      ],
      const SizedBox(height: 28),
      if (paused)
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Reanudar'),
          onPressed: focus.resume,
        )
      else if (onBreak)
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.skip_next),
          label: const Text('Saltar descanso'),
          onPressed: focus.skipBreak,
        )
      else
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.pause),
          label: const Text('Pausar (emergencia)'),
          onPressed: () => _pause(context),
        ),
      if (DesktopShell.isDesktop) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.picture_in_picture_alt),
          label: const Text('Temporizador flotante'),
          onPressed: DesktopShell.instance.showMini,
        ),
      ],
      const SizedBox(height: 12),
      if (focus.canStop)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.stop),
          label: const Text('Terminar sesión'),
          onPressed: () => _stop(context),
        )
      else
        Text(
          'Sesión estricta: no se puede terminar antes de tiempo.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
    ];
  }

  Future<void> _pause(BuildContext context) async {
    final strict = focus.session?.strict ?? false;
    final choice = await showModalBottomSheet<Duration?>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                strict
                    ? 'Pausa para atender algo urgente. Se suma al final de la sesión (máx. 30 min; luego puedes pausar otra vez).'
                    : 'Pausa para atender algo urgente. El tiempo que te queda se conserva.',
              ),
            ),
            for (final m in const [5, 10, 15, 30])
              ListTile(
                leading: const Icon(Icons.pause_circle_outline),
                title: Text('$m minutos'),
                onTap: () => Navigator.pop(ctx, Duration(minutes: m)),
              ),
            if (!strict)
              ListTile(
                leading: const Icon(Icons.all_inclusive),
                title: const Text('Hasta que la reanude'),
                onTap: () => Navigator.pop(ctx, const Duration(days: 999)),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    await focus.pause(choice.inDays >= 999 ? null : choice);
  }

  Future<void> _stop(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Terminar la sesión?'),
        content: Text('Llevas ${_mins(focus.elapsedFocus.inMinutes)} de concentración. '
            'Si es solo una distracción, aguanta un poco más: ya casi.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Terminar')),
        ],
      ),
    );
    if (ok == true) await focus.stop();
  }

  // ---------------------------------------------------------------- utilidades

  Widget _stat(ThemeData theme, String label, String value) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );

  Widget _label(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(text, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
      );

  static String _mins(int m) {
    if (m < 60) return '$m min';
    final h = m ~/ 60;
    final r = m % 60;
    return r == 0 ? '$h h' : '$h h $r min';
  }
}

/// Sitios y apps propios para bloquear durante las sesiones.
class _CustomEditor extends StatefulWidget {
  const _CustomEditor({required this.state});

  final AppState state;

  @override
  State<_CustomEditor> createState() => _CustomEditorState();
}

class _CustomEditorState extends State<_CustomEditor> {
  final _controller = TextEditingController();
  String? _error;

  FocusController get focus => widget.state.focus;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _addDomain() async {
    final d = AppState.normalizeDomain(_controller.text);
    if (d == null) {
      setState(() => _error = 'Escribe un sitio válido, por ejemplo ejemplo.com');
      return;
    }
    await focus.addDomain(d);
    _controller.clear();
    setState(() => _error = null);
  }

  Future<void> _addApp() async {
    final apps = await widget.state.blocker.getLaunchableApps();
    if (!mounted) return;
    final picked = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AppPicker(apps: apps.where((a) => !focus.customApps.containsKey(a.$1.toLowerCase())).toList()),
    );
    if (picked != null) await focus.addApp(picked.$1, picked.$2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: focus,
      builder: (context, _) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text('Tus sitios y apps', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: 'ejemplo.com',
                labelText: 'Añadir sitio',
                errorText: _error,
                suffixIcon: IconButton(icon: const Icon(Icons.add), onPressed: _addDomain),
              ),
              onSubmitted: (_) => _addDomain(),
            ),
            for (final d in focus.customDomains)
              ListTile(
                leading: const Icon(Icons.public),
                title: Text(d),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Quitar',
                  onPressed: focus.active ? null : () => focus.removeDomain(d),
                ),
              ),
            const SizedBox(height: 16),
            OutlinedButton.icon(icon: const Icon(Icons.apps), label: const Text('Añadir app'), onPressed: _addApp),
            for (final e in focus.customApps.entries)
              ListTile(
                leading: const Icon(Icons.apps),
                title: Text(e.value),
                subtitle: Text(e.key),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Quitar',
                  onPressed: focus.active ? null : () => focus.removeApp(e.key),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
