import 'package:flutter/material.dart';

import '../services/desktop_shell.dart';
import '../state/focus_controller.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Temporizador flotante del modo concentración (Windows): una tarjeta pequeña,
/// siempre visible encima de las demás ventanas, que se puede arrastrar.
class MiniFocusView extends StatelessWidget {
  const MiniFocusView({super.key, required this.focus});

  final FocusController focus;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: focus,
      builder: (context, _) {
        // La sesión terminó: se vuelve a Focus completo para ver el resultado.
        if (!focus.active) {
          WidgetsBinding.instance.addPostFrameCallback((_) => DesktopShell.instance.closeMini(openFull: true));
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        final s = focus.session!;
        final paused = focus.paused;
        final onBreak = focus.onBreak;
        final remaining = focus.remaining;
        final length = focus.phaseLength;

        final Color color;
        String label;
        if (paused) {
          color = Colors.amber;
          final left = focus.pauseLeft;
          label = left == null ? 'En pausa' : 'En pausa · vuelve en ${formatCountdown(left)}';
        } else if (onBreak) {
          color = kSuccess;
          label = 'Descanso';
        } else {
          color = theme.colorScheme.primary;
          label = s.mode == FocusMode.pomodoro ? 'Concentración · ${focus.workBlock}/${s.workBlocks}' : 'Concentración';
        }
        if (s.strict && !paused) label = '$label · 🔒';
        final time = remaining != null ? formatCountdown(remaining) : formatCountdown(focus.elapsedFocus);
        final progress = (remaining == null || length == null || length.inSeconds <= 0)
            ? null
            : (1 - remaining.inSeconds / length.inSeconds).clamp(0.0, 1.0).toDouble();

        return Material(
          color: const Color(0xFF162022),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => DesktopShell.instance.startDragging(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                  ),
                                ),
                              ],
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                time,
                                maxLines: 1,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (paused)
                        _button(Icons.play_arrow, 'Reanudar', focus.resume)
                      else if (onBreak)
                        _button(Icons.skip_next, 'Saltar descanso', focus.skipBreak)
                      else
                        _button(Icons.pause, 'Pausar 10 min (emergencia)', () => focus.pause(const Duration(minutes: 10))),
                      _button(Icons.open_in_full, 'Abrir Focus', () => DesktopShell.instance.closeMini(openFull: true)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress ?? (remaining == null ? null : 0),
                        minHeight: 4,
                        color: color,
                        backgroundColor: color.withValues(alpha: 0.18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Sin tooltip: en una ventana de 92 px de alto el globo de ayuda no cabe y la tapaba entera.
  // La descripción queda para los lectores de pantalla.
  Widget _button(IconData icon, String label, VoidCallback onPressed) => Semantics(
        label: label,
        button: true,
        child: IconButton(
          icon: Icon(icon, size: 20),
          visualDensity: VisualDensity.compact,
          onPressed: onPressed,
        ),
      );
}
