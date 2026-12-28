import 'dart:async';

import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../state/steps.dart';

const _letters = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

/// 8234 -> "8.234".
String formatSteps(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// 3.456 -> "3,5 km"; menos de 1 km con dos decimales.
String formatKm(double km) => '${km.toStringAsFixed(km < 1 ? 2 : 1).replaceAll('.', ',')} km';

/// Pasos del día, meta, kilómetros, últimos 7 días y la prueba de los 100 pasos.
class StepsScreen extends StatelessWidget {
  const StepsScreen({super.key, required this.state});

  final AppState state;

  StepsController get steps => state.steps;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pasos')),
      body: ListenableBuilder(
        listenable: Listenable.merge([steps, state]),
        builder: (context, _) {
          final theme = Theme.of(context);
          final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
          if (steps.loaded && !steps.available) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Este teléfono no tiene contador de pasos.'),
            );
          }
          if (steps.loaded && !steps.permitted) return _permission(context, theme);
          final now = state.now;
          final today = steps.on(now);
          final stride = steps.stride(state.body);
          final progress = (today / steps.goal).clamp(0.0, 1.0);
          final streak = steps.streak(now);
          return RefreshIndicator(
            onRefresh: steps.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Hoy', style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(formatSteps(today), style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text('de ${formatSteps(steps.goal)} pasos', style: theme.textTheme.bodyLarge),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(value: progress, minHeight: 10),
                        ),
                        const SizedBox(height: 12),
                        Text('📍 ${formatKm(StepsController.km(today, stride))} recorridos', style: theme.textTheme.titleMedium),
                        if (today >= steps.goal) ...[
                          const SizedBox(height: 6),
                          const Text('🎉 ¡Meta del día cumplida!'),
                        ],
                        if (streak > 1) ...[
                          const SizedBox(height: 6),
                          Text('🔥 $streak días seguidos cumpliendo tu meta'),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _week(context, theme, muted, stride),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.flag_outlined),
                        title: const Text('Meta diaria'),
                        trailing: Text('${formatSteps(steps.goal)} pasos', style: theme.textTheme.titleSmall),
                        onTap: () => _pickGoal(context),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.straighten),
                        title: const Text('Largo de tu paso'),
                        subtitle: Text(_strideText()),
                        trailing: Text('$stride cm', style: theme.textTheme.titleSmall),
                        onTap: () => _editStride(context),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.directions_walk),
                        title: const Text('Probar la precisión'),
                        subtitle: const Text('Camina 100 pasos y compara con lo que cuenta el teléfono.'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => StepTestPage(state: state)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Los cuenta el sensor del teléfono, aunque Focus esté cerrado: llévalo contigo '
                  '(bolsillo o pecho) para que cuenten. Los kilómetros salen de tus pasos × el largo de tu paso.',
                  style: muted,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _strideText() {
    if (steps.strideOverride != null) return 'Elegido por ti';
    final h = state.body?.height;
    if (StepsController.strideFromHeight(h, state.body?.sex) != null) return 'Calculado con tu altura (${h!.round()} cm)';
    return 'Aproximado. Pon tu altura en Cuerpo › Perfil o mídelo.';
  }

  Widget _permission(BuildContext context, ThemeData theme) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('👣', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          Text('Cuenta tus pasos', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text(
            'Focus usa el contador de pasos del teléfono: un sensor de bajo consumo que funciona aunque la '
            'app esté cerrada. Android pide el permiso de "Actividad física". Los pasos se quedan en tu teléfono.',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Icons.directions_walk),
            label: const Text('Permitir'),
            onPressed: () async {
              final ok = await steps.requestPermission();
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: const Text('Actívalo en Permisos › Actividad física.'),
                  action: SnackBarAction(label: 'Abrir', onPressed: state.blocker.openAppInfo),
                ));
              }
            },
          ),
        ],
      );

  /// Barras de los últimos 7 días con la línea de la meta.
  Widget _week(BuildContext context, ThemeData theme, TextStyle? muted, int stride) {
    final now = state.now;
    final days = steps.lastDays(now, 7);
    final total = days.fold<int>(0, (s, d) => s + d.$2);
    final maxV = [steps.goal, ...days.map((d) => d.$2)].reduce((a, b) => a > b ? a : b) * 1.1;
    const height = 140.0;
    final goalY = steps.goal / maxV * height;
    final color = theme.colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Últimos 7 días', style: theme.textTheme.titleSmall),
            Text('${formatSteps(total)} pasos · ${formatKm(StepsController.km(total, stride))} · '
                'media ${formatSteps(total ~/ 7)} al día', style: muted),
            const SizedBox(height: 16),
            SizedBox(
              height: height,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: goalY,
                    child: Container(height: 1, color: theme.colorScheme.outline),
                  ),
                  Positioned(
                    right: 0,
                    bottom: goalY + 2,
                    child: Text('meta', style: muted),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (day, value) in days)
                        Expanded(
                          child: Tooltip(
                            message: '${formatSteps(value)} pasos',
                            triggerMode: TooltipTriggerMode.tap,
                            child: Container(
                              color: Colors.transparent, // área táctil más grande que la barra
                              height: height,
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                width: 18,
                                height: value == 0 ? 2 : (value / maxV * height).clamp(2.0, height),
                                decoration: BoxDecoration(
                                  color: day.day == now.day && day.month == now.month ? color : color.withValues(alpha: 0.55),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final (day, value) in days)
                  Expanded(
                    child: Column(
                      children: [
                        Text(_letters[day.weekday - 1], style: theme.textTheme.labelMedium),
                        Text(value >= steps.goal ? '✓' : '', style: muted),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickGoal(BuildContext context) async {
    const options = [4000, 6000, 8000, 10000, 12000, 15000];
    final v = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in options)
              ListTile(
                title: Text('${formatSteps(o)} pasos'),
                subtitle: o == 8000 ? const Text('Recomendado para empezar') : null,
                trailing: o == steps.goal ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, o),
              ),
          ],
        ),
      ),
    );
    if (v != null) await steps.setGoal(v);
  }

  Future<void> _editStride(BuildContext context) async {
    final controller = TextEditingController(text: '${steps.stride(state.body)}');
    final fromHeight = StepsController.strideFromHeight(state.body?.height, state.body?.sex);
    final v = await showDialog<int?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Largo de tu paso'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Para medirlo: camina 10 pasos normales, mide la distancia en centímetros y divídela entre 10.'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(suffixText: 'cm'),
            ),
          ],
        ),
        actions: [
          if (fromHeight != null && steps.strideOverride != null)
            TextButton(onPressed: () => Navigator.pop(ctx, -1), child: const Text('Usar mi altura')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(controller.text.trim())),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (v == null) return;
    await steps.setStride(v < 0 ? null : v);
  }
}

/// Prueba de los 100 pasos: cuenta en vivo desde que tocas "Empezar".
class StepTestPage extends StatefulWidget {
  const StepTestPage({super.key, required this.state});

  final AppState state;

  @override
  State<StepTestPage> createState() => _StepTestPageState();
}

enum _Phase { idle, running, reading, done }

class _StepTestPageState extends State<StepTestPage> {
  _Phase _phase = _Phase.idle;
  int _count = 0;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    widget.state.blocker.stopLiveSteps();
    super.dispose();
  }

  Future<void> _start() async {
    final ok = await widget.state.blocker.startLiveSteps();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo usar el contador de pasos.')));
      return;
    }
    setState(() {
      _phase = _Phase.running;
      _count = 0;
    });
    _poll = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      final n = await widget.state.blocker.liveSteps();
      if (mounted && n != _count) setState(() => _count = n);
    });
  }

  /// El contador puede ir unos segundos por detrás: se espera antes de dar el resultado.
  Future<void> _stop() async {
    setState(() => _phase = _Phase.reading);
    await Future<void>.delayed(const Duration(seconds: 4));
    _poll?.cancel();
    final n = await widget.state.blocker.liveSteps();
    await widget.state.blocker.stopLiveSteps();
    if (!mounted) return;
    setState(() {
      _count = n;
      _phase = _Phase.done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diff = (_count - 100).abs();
    final (verdict, detail) = diff <= 5
        ? ('✅ Muy preciso', 'Puedes fiarte de tus pasos en esa posición.')
        : diff <= 10
            ? ('👍 Bastante preciso', 'Un error de ±10 % es normal en contadores de pasos.')
            : ('⚠️ Poco preciso así', 'Prueba con el teléfono más firme (bolsillo del pantalón o ajustado al pecho) y repite.');
    return Scaffold(
      appBar: AppBar(title: const Text('Prueba de 100 pasos')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_phase == _Phase.idle) ...[
                const Text('1. Pon el teléfono donde lo llevas normalmente (bolsillo o pecho).\n'
                    '2. Toca "Empezar".\n'
                    '3. Camina normal y cuenta tú 100 pasos.\n'
                    '4. Detente y toca "Terminar".'),
                const Spacer(),
              ] else ...[
                const Spacer(),
                Text(_phase == _Phase.done ? 'El teléfono contó' : 'Pasos', textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                Text('$_count', textAlign: TextAlign.center, style: theme.textTheme.displayLarge?.copyWith(fontWeight: FontWeight.w700)),
                if (_phase == _Phase.running)
                  Text('Los primeros pasos pueden tardar unos segundos en aparecer.',
                      textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                if (_phase == _Phase.reading)
                  const Padding(padding: EdgeInsets.only(top: 12), child: Center(child: CircularProgressIndicator())),
                if (_phase == _Phase.done) ...[
                  const SizedBox(height: 16),
                  Text(verdict, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(detail, textAlign: TextAlign.center),
                ],
                const Spacer(),
              ],
              if (_phase == _Phase.idle || _phase == _Phase.done)
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: _start,
                  child: Text(_phase == _Phase.done ? 'Repetir' : 'Empezar'),
                ),
              if (_phase == _Phase.running)
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: _stop,
                  child: const Text('Terminar'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
