import 'package:flutter/material.dart';

import '../data/quotes.dart';
import '../state/app_state.dart';
import '../state/steps.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/streak_ring.dart';
import 'checkin.dart';
import 'reasons_screen.dart';
import 'settings_screen.dart';
import 'sleep_screen.dart';
import 'steps_screen.dart';
import 'sos_screen.dart';
import 'update_sheet.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.state,
    required this.onOpenProtection,
    required this.onOpenBody,
  });

  final AppState state;
  final VoidCallback onOpenProtection;
  final VoidCallback onOpenBody;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final streak = state.streak;
    final caption =
        '${two(streak.inHours.remainder(24))}h ${two(streak.inMinutes.remainder(60))}m ${two(streak.inSeconds.remainder(60))}s';
    final next = state.nextMilestone;
    final status = state.status;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Focus', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Ajustes',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => SettingsScreen(state: state)),
                ),
              ),
            ],
          ),
          if (state.update case final update?) ...[
            const SizedBox(height: 8),
            Card(
              color: theme.colorScheme.primaryContainer,
              child: ListTile(
                leading: const Icon(Icons.system_update),
                title: Text('Focus ${update.version} disponible'),
                subtitle: const Text('Toca para ver las novedades y actualizar.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showUpdateSheet(context, state, update),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Center(
            child: StreakRing(
              progress: state.progressToNextMilestone,
              days: state.streakDays,
              caption: caption,
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              next == null
                  ? '¡Superaste todos los hitos! Sigue así.'
                  : 'Próximo hito: ${daysLabel(next)} · Mejor racha: ${daysLabel(state.bestStreakDays)}',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 14),
          if (state.blocker.isSupported) _BodyChip(state: state, onTap: onOpenBody),
          const SizedBox(height: 14),
          if (status.isSupported && !status.isActive)
            Card(
              color: kDanger.withAlpha(40),
              child: ListTile(
                leading: const Icon(Icons.shield_outlined, color: kDanger),
                title: Text(status.interrupted ? 'La protección se apagó' : 'La protección está apagada'),
                subtitle: const Text('Toca para activarla de nuevo.'),
                onTap: onOpenProtection,
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: kSos,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(58),
              textStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.sos),
            label: const Text('Tengo ganas · Ayúdame'),
            onPressed: () => _openSos(context),
          ),
          const SizedBox(height: 16),
          CheckInCard(state: state),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Frase del día', style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  Text(quoteOfTheDay(state.now), style: theme.textTheme.titleMedium?.copyWith(height: 1.4)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              leading: const Icon(Icons.favorite_outline),
              title: const Text('Mis razones'),
              subtitle: Text(
                state.reasons.isEmpty
                    ? 'Escribe por qué haces esto. Lo verás cuando más lo necesites.'
                    : state.reasonOfTheDay,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ReasonsScreen(state: state)),
              ),
            ),
          ),
          if (state.steps.supported) ...[
            const SizedBox(height: 8),
            ListenableBuilder(
              listenable: state.steps,
              builder: (context, _) {
                final st = state.steps;
                final today = st.on(state.now);
                final sub = !st.loaded || st.ready
                    ? '${formatSteps(today)} de ${formatSteps(st.goal)} · '
                        '${formatKm(StepsController.km(today, st.stride(state.body)))}'
                    : 'Cuenta tus pasos y kilómetros con el sensor del teléfono.';
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    leading: const Icon(Icons.directions_walk),
                    title: const Text('Pasos de hoy'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sub),
                        if (st.ready) ...[
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(value: (today / st.goal).clamp(0.0, 1.0), minHeight: 6),
                          ),
                        ],
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => StepsScreen(state: state)),
                    ),
                  ),
                );
              },
            ),
          ],
          if (state.sleep.supported) ...[
            const SizedBox(height: 8),
            ListenableBuilder(
              listenable: state.sleep,
              builder: (context, _) {
                final sl = state.sleep;
                final st = sl.status;
                final s = sl.settings;
                String sub;
                if (!s.enabled) {
                  sub = 'Modo noche y un despertador que solo se apaga levantándote a escanear tu código.';
                } else if (st.nightActive && st.nightUntil != null) {
                  sub = 'Modo noche activo hasta las ${formatMinutes(st.nightUntil!.hour * 60 + st.nightUntil!.minute)}.';
                } else {
                  sub = 'A dormir a las ${formatMinutes(s.bed)} · despertar a las ${formatMinutes(s.wake)}'
                      '${sl.streak > 0 ? ' · 🔥 ${sl.streak}' : ''}';
                }
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    leading: const Icon(Icons.bedtime_outlined),
                    title: const Text('Sueño'),
                    subtitle: Text(sub),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => SleepScreen(state: state)),
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: TextButton(
              onPressed: () => _confirmRelapse(context),
              child: const Text('Tuve una recaída'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSos(BuildContext context) => openSos(context, state);

  Future<void> _confirmRelapse(BuildContext context) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Está bien. Respira.'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Una caída no borra lo que has avanzado: llevabas ${daysLabel(state.streakDays)} y eso sigue contando. '
              'Lo importante es levantarte ahora mismo.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '¿Qué la provocó? (opcional)',
                hintText: 'Aburrimiento, estrés, de noche en la cama…',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Empezar de nuevo')),
        ],
      ),
    );
    final note = controller.text;
    if (confirmed == true) {
      final triggers = context.mounted
          ? await pickTriggers(context, title: '¿Qué la provocó?')
          : null;
      await state.registerRelapse(note: note, triggers: triggers ?? const []);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Nueva racha iniciada. Tu mejor marca: ${daysLabel(state.bestStreakDays)}. ¡Vamos!')),
        );
      }
    }
  }
}

/// Racha física: entrenamientos de la semana (datos de Mi Rutina).
class _BodyChip extends StatelessWidget {
  const _BodyChip({required this.state, required this.onTap});

  final AppState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = state.body;
    final String text;
    if (body == null || !body.hasProfile) {
      text = 'Crea tu rutina de gimnasio en Cuerpo';
    } else {
      final week = body.thisWeek(state.now);
      final streak = body.weekStreak(state.now);
      text = '$week/${body.weekGoal} entrenamientos esta semana'
          '${streak > 0 ? ' · $streak ${streak == 1 ? 'semana' : 'semanas'} seguidas' : ''}';
    }
    return Center(
      child: ActionChip(
        avatar: const Text('💪'),
        label: Text(text, style: theme.textTheme.bodyMedium),
        onPressed: onTap,
      ),
    );
  }
}
