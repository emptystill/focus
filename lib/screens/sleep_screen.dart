import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../state/app_state.dart';
import '../state/sleep.dart';
import '../utils/format.dart';
import 'app_block_screen.dart' show AppPicker;

const _dayLetters = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
const _dayNames = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// Horario de sueño: modo noche y despertador que solo se apaga con tu QR.
class SleepScreen extends StatelessWidget {
  const SleepScreen({super.key, required this.state});

  final AppState state;

  SleepController get sleep => state.sleep;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sueño')),
      body: ListenableBuilder(
        listenable: Listenable.merge([sleep, state.clock, state]),
        builder: (context, _) {
          final theme = Theme.of(context);
          final s = sleep.draft;
          final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _statusCard(context, theme),
              if (sleep.pending != null) _pendingCard(context, theme),
              if (sleep.settings.enabled && !state.status.guardEnabled)
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: const ListTile(
                    leading: Icon(Icons.warning_amber),
                    title: Text('Activa el escudo avanzado'),
                    subtitle: Text('Sin él, el modo noche no bloquea apps y podrías salir de la pantalla de la alarma. '
                        'Actívalo en la pestaña Protección.'),
                  ),
                ),
              if (sleep.settings.enabled && sleep.settings.alarm && !sleep.status.fullScreenOk)
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: ListTile(
                    leading: const Icon(Icons.fullscreen),
                    title: const Text('Permite la alarma a pantalla completa'),
                    subtitle: const Text('Para que la alarma aparezca aunque el teléfono esté bloqueado.'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: state.blocker.openFullScreenSettings,
                  ),
                ),
              const SizedBox(height: 8),
              Text('Horario', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.bedtime_outlined),
                      title: const Text('Hora de dormir'),
                      trailing: Text(formatMinutes(s.bed), style: theme.textTheme.titleLarge),
                      onTap: () => _pickTime(context, bed: true),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.wb_sunny_outlined),
                      title: const Text('Hora de despertar'),
                      trailing: Text(formatMinutes(s.wake), style: theme.textTheme.titleLarge),
                      onTap: () => _pickTime(context, bed: false),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Días que te levantas a esa hora'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (var d = 1; d <= 7; d++)
                                FilterChip(
                                  label: Text(_dayLetters[d - 1]),
                                  showCheckmark: false,
                                  selected: s.days.contains(d),
                                  onSelected: (on) => _change(
                                    context,
                                    s.copyWith(days: on ? {...s.days, d} : (Set.of(s.days)..remove(d))),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('El modo noche es la noche anterior a cada uno de esos días. '
                              'Duermes ${_hours(s.nightMinutes)}.', style: muted),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.nights_stay_outlined),
                      title: const Text('Modo noche'),
                      subtitle: const Text('De la hora de dormir a la de despertar solo funciona lo esencial: '
                          'llamadas, mensajes, reloj y las apps que permitas.'),
                      value: s.night,
                      onChanged: (v) => _change(context, s.copyWith(night: v)),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.alarm),
                      title: const Text('Despertador con QR'),
                      subtitle: const Text('Sin posponer. Solo se apaga escaneando tu código, y 5 minutos después '
                          'te pregunta si sigues despierto.'),
                      value: s.alarm,
                      onChanged: (v) => _change(context, s.copyWith(alarm: v)),
                    ),
                  ],
                ),
              ),
              if (s.night) ...[
                const SizedBox(height: 16),
                Text('Apps permitidas de noche', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text('Siempre funcionan: llamadas, mensajes SMS, reloj, teclado, Ajustes y Focus.', style: muted),
                const SizedBox(height: 6),
                Card(
                  child: Column(
                    children: [
                      for (final e in (s.allow.entries.toList()..sort((a, b) => a.value.compareTo(b.value))))
                        ListTile(
                          leading: const Icon(Icons.check_circle_outline),
                          title: Text(e.value),
                          trailing: IconButton(
                            icon: const Icon(Icons.close),
                            tooltip: 'Quitar',
                            onPressed: () => _change(context, s.copyWith(allow: Map.of(s.allow)..remove(e.key))),
                          ),
                        ),
                      ListTile(
                        leading: const Icon(Icons.add),
                        title: const Text('Permitir una app'),
                        subtitle: const Text('Por ejemplo WhatsApp o una app de música para dormir.'),
                        onTap: () => _addApp(context),
                      ),
                    ],
                  ),
                ),
              ],
              if (s.alarm) ...[
                const SizedBox(height: 16),
                Text('Tu código QR', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                _qrCard(context, theme, muted),
              ],
              if (sleep.status.log.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Tus mañanas', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                _history(theme, muted),
              ],
            ],
          );
        },
      ),
    );
  }

  static String _hours(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }

  String _when(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day).difference(today).inDays;
    final day = d == 0 ? 'hoy' : d == 1 ? 'mañana' : 'el ${_dayNames[t.weekday - 1]}';
    return '$day a las ${formatMinutes(t.hour * 60 + t.minute)}';
  }

  Widget _statusCard(BuildContext context, ThemeData theme) {
    final st = sleep.status;
    final on = sleep.settings.enabled;
    String text;
    if (!on) {
      text = 'Elige tu horario y actívalo. A la hora de dormir el teléfono deja de ser entretenido, '
          'y por la mañana la alarma no se apaga hasta que te levantes a escanear tu código.';
    } else if (st.nightActive && st.nightUntil != null) {
      text = '🌙 Modo noche activo hasta las ${formatMinutes(st.nightUntil!.hour * 60 + st.nightUntil!.minute)}.';
    } else if (st.nextWake != null) {
      final s = sleep.settings;
      text = s.alarm ? '⏰ Próxima alarma: ${_when(st.nextWake!)}.' : '🌙 Próxima noche: ${_when(st.nextWake!.subtract(Duration(minutes: s.nightMinutes)))}.';
    } else {
      text = 'Elige al menos un día.';
    }
    final streak = sleep.streak;
    return Card(
      color: on ? theme.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('😴', style: TextStyle(fontSize: 28)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(on ? 'Horario de sueño activo' : 'Duerme y despierta a tu hora',
                      style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(text),
            if (on && streak > 0) ...[
              const SizedBox(height: 6),
              Text('🔥 $streak ${streak == 1 ? 'mañana' : 'mañanas'} seguidas despertando a tiempo.'),
            ],
            if (!on) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.bedtime),
                label: const Text('Activar'),
                onPressed: sleep.draft.days.isEmpty ? null : () => _change(context, sleep.draft.copyWith(enabled: true)),
              ),
            ] else if (sleep.pending == null || sleep.pending!.enabled) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => _change(context, sleep.draft.copyWith(enabled: false)),
                  child: const Text('Desactivar'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<String> _describe(SleepSettings from, SleepSettings to) => [
        if (!to.enabled) 'Desactivar el horario de sueño',
        if (to.enabled && from.night && !to.night) 'Apagar el modo noche',
        if (to.enabled && from.alarm && !to.alarm) 'Apagar el despertador',
        if (to.enabled && from.bed != to.bed) 'Hora de dormir: ${formatMinutes(from.bed)} → ${formatMinutes(to.bed)}',
        if (to.enabled && from.wake != to.wake) 'Hora de despertar: ${formatMinutes(from.wake)} → ${formatMinutes(to.wake)}',
        if (to.enabled && from.days.difference(to.days).isNotEmpty)
          'Quitar ${from.days.difference(to.days).map((d) => _dayNames[d - 1]).join(', ')}',
        if (to.enabled)
          for (final e in to.allow.entries)
            if (!from.allow.containsKey(e.key)) 'Permitir ${e.value} de noche',
      ];

  Widget _pendingCard(BuildContext context, ThemeData theme) {
    final now = state.now;
    final remaining = sleep.pendingRemaining(now);
    final ready = sleep.canApplyPending(now);
    final changes = _describe(sleep.settings, sleep.pending!);
    final mm = remaining.inMinutes.toString().padLeft(2, '0');
    final ss = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    return Card(
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ready ? 'Ya puedes aplicar el cambio' : '⏳ Cambio en espera: $mm:$ss', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            for (final c in changes) Text('• $c'),
            const SizedBox(height: 6),
            Text(
              ready
                  ? 'Tienes 10 minutos para confirmarlo; si no, se descarta.'
                  : 'Relajar tu horario tiene la misma espera de 45 minutos que desactivar la protección. '
                      'Si era un impulso, pasará.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: sleep.cancelPending, child: const Text('Mantener como estaba')),
                if (ready) FilledButton(onPressed: sleep.applyPending, child: const Text('Aplicar')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _qrCard(BuildContext context, ThemeData theme, TextStyle? muted) {
    final code = sleep.settings.code;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(data: code, size: 180, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 8),
            Text('Código de respaldo: ${sleep.settings.backup}', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(
              'Imprímelo o guárdalo en otro dispositivo y déjalo lejos de la cama: en el baño o la cocina. '
              'Si el QR se daña, sirve el código de respaldo.',
              textAlign: TextAlign.center,
              style: muted,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.download),
                  label: const Text('Guardar imagen'),
                  onPressed: () => _saveQr(context),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Probar escaneo'),
                  onPressed: () => _testScan(context),
                ),
              ],
            ),
            TextButton(onPressed: () => _regenerate(context), child: const Text('Crear un código nuevo')),
          ],
        ),
      ),
    );
  }

  Widget _history(ThemeData theme, TextStyle? muted) {
    final items = sleep.status.log.reversed.take(7).toList();
    return Card(
      child: Column(
        children: [
          for (final r in items)
            ListTile(
              leading: Text(r.onTime ? '✅' : '❌', style: const TextStyle(fontSize: 22)),
              title: Text('${_dayNames[r.alarm.weekday - 1]} ${r.alarm.day}'),
              subtitle: Text([
                if (r.stop != null)
                  'Te levantaste a las ${formatMinutes(r.stop!.hour * 60 + r.stop!.minute)}'
                      '${r.toStop!.inMinutes > 0 ? ' (${r.toStop!.inMinutes} min tras la alarma)' : ''}'
                else
                  'No apagaste la alarma',
                if (r.missed && r.stop != null) 'No respondiste "¿Sigues despierto?"',
                if (r.blocked > 0) 'De noche intentaste abrir apps ${r.blocked} ${r.blocked == 1 ? 'vez' : 'veces'}',
              ].join('\n')),
            ),
        ],
      ),
    );
  }

  // ---------------- Acciones ----------------

  Future<void> _change(BuildContext context, SleepSettings next) async {
    final applied = await sleep.update(next);
    if (!context.mounted || applied) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Ese cambio relaja tu horario: podrás aplicarlo en 45 minutos.'),
    ));
  }

  Future<void> _pickTime(BuildContext context, {required bool bed}) async {
    final s = sleep.draft;
    final m = bed ? s.bed : s.wake;
    final t = await showTimePicker(
      context: context,
      helpText: bed ? 'Hora de dormir' : 'Hora de despertar',
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (t == null || !context.mounted) return;
    final v = t.hour * 60 + t.minute;
    await _change(context, bed ? s.copyWith(bed: v) : s.copyWith(wake: v));
  }

  Future<void> _addApp(BuildContext context) async {
    final apps = await state.blocker.getLaunchableApps();
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AppPicker(apps: apps.where((a) => !sleep.draft.allow.containsKey(a.$1)).toList()),
    );
    if (picked == null || !context.mounted) return;
    final s = sleep.draft;
    await _change(context, s.copyWith(allow: {...s.allow, picked.$1: picked.$2}));
  }

  Future<void> _regenerate(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Crear un código nuevo?'),
        content: const Text('El QR que imprimiste dejará de servir. Tendrás que imprimir el nuevo antes de la próxima alarma.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Crear')),
        ],
      ),
    );
    if (ok == true) await sleep.regenerateCode();
  }

  /// PNG para imprimir: QR grande, código de respaldo y una línea de ayuda.
  Future<void> _saveQr(BuildContext context) async {
    const w = 1000.0, h = 1250.0, qr = 800.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
    canvas.save();
    canvas.translate((w - qr) / 2, 100);
    QrPainter(
      data: sleep.settings.code,
      version: QrVersions.auto,
      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
      dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
    ).paint(canvas, const Size(qr, qr));
    canvas.restore();
    void text(String s, double y, double size, {FontWeight weight = FontWeight.normal}) {
      final tp = TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: Colors.black, fontSize: size, fontWeight: weight)),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: w - 80);
      tp.paint(canvas, Offset((w - tp.width) / 2, y));
    }

    text('Focus · Despertador', 30, 40, weight: FontWeight.w600);
    text('Respaldo: ${sleep.settings.backup}', 940, 52, weight: FontWeight.w700);
    text('Escanéalo con Focus para apagar la alarma.\nDéjalo lejos de la cama.', 1040, 34);
    final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    final ok = await state.blocker.saveImage(data.buffer.asUint8List(), 'focus-despertador.png');
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? 'Imagen guardada. Imprímela o ábrela en otro dispositivo.' : 'No se guardó la imagen.'),
    ));
  }

  Future<void> _testScan(BuildContext context) async {
    final result = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const _TestScanPage()));
    if (result == null || !context.mounted) return;
    final ok = sleep.matchesCode(result);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? '✅ Funciona: ese es tu código.' : '❌ Ese no es tu código actual. Imprime el de esta pantalla.'),
    ));
  }
}

class _TestScanPage extends StatefulWidget {
  const _TestScanPage();

  @override
  State<_TestScanPage> createState() => _TestScanPageState();
}

class _TestScanPageState extends State<_TestScanPage> {
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Probar escaneo')),
      body: MobileScanner(
        controller: _controller,
        onDetect: (capture) {
          if (_done) return;
          final v = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
          if (v == null) return;
          _done = true;
          Navigator.pop(context, v);
        },
      ),
    );
  }
}
