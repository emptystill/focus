import 'package:flutter/material.dart';

import '../data/quotes.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'checkin.dart';
import 'reasons_screen.dart';
import 'settings_screen.dart';

/// Abre el SOS y, si el usuario supera la tentación, lo celebra.
Future<void> openSos(BuildContext context, AppState state, {String? blockedMessage}) async {
  final won = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => SosScreen(state: state, blockedMessage: blockedMessage)),
  );
  if (won == null && state.trainNowPending) {
    state.trainNowPending = false;
    state.requestTrainNow();
    return;
  }
  if (won == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('¡Bien hecho! Llevas ${state.urgesDefeated} tentaciones superadas.')),
    );
  }
}

/// Modo SOS: respiración guiada (4 s inhalar · 4 s mantener · 6 s exhalar),
/// el "porqué" del usuario, una frase y acciones concretas.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key, required this.state, this.blockedMessage});

  final AppState state;

  /// Motivo, si se abrió porque el escudo detuvo algo.
  final String? blockedMessage;

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> with SingleTickerProviderStateMixin {
  static const _cycleSeconds = 14.0;

  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(seconds: 14))
    ..repeat();
  final String _quote = randomQuote();

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  static const _helpMessage =
      'Hola, estoy pasando un momento difícil y me vendría bien hablar un rato. ¿Tienes un minuto?';

  Widget _contactCard(ThemeData theme) {
    final s = widget.state;
    if (!s.blocker.canContact) return const SizedBox.shrink();
    if (!s.hasContact) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.person_add_alt),
          title: const Text('Añade un contacto de confianza'),
          subtitle: const Text('Hablar con alguien es de lo que más ayuda en este momento.'),
          onTap: () async {
            await editEmergencyContact(context, s);
            if (mounted) setState(() {});
          },
        ),
      );
    }
    final name = s.contactName.isEmpty ? 'tu contacto' : s.contactName;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Habla con $name', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.chat),
                  label: const Text('WhatsApp'),
                  onPressed: () => _contact('whatsapp'),
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.call),
                  label: const Text('Llamar'),
                  onPressed: () => _contact('call'),
                ),
                if (s.blocker.isSupported)
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.sms_outlined),
                    label: const Text('SMS'),
                    onPressed: () => _contact('sms'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _contact(String type) async {
    final ok = await widget.state.blocker.contact(type, widget.state.contactPhone, _helpMessage);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir. Revisa el número en Ajustes.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reasons = widget.state.reasons;
    final letter = widget.state.letter;

    return Scaffold(
      appBar: AppBar(title: const Text('Respira. Esto pasará.')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (widget.blockedMessage != null)
            Card(
              color: kSos.withAlpha(40),
              child: ListTile(
                leading: const Icon(Icons.shield, color: kSos),
                title: const Text('Focus te protegió'),
                subtitle: Text(widget.blockedMessage!),
              ),
            ),
          Center(
            child: AnimatedBuilder(
              animation: _breath,
              builder: (context, _) {
                final t = _breath.value * _cycleSeconds;
                String label;
                double scale;
                if (t < 4) {
                  label = 'Inhala…';
                  scale = 0.55 + 0.45 * (t / 4);
                } else if (t < 8) {
                  label = 'Mantén';
                  scale = 1;
                } else {
                  label = 'Exhala…';
                  scale = 1 - 0.45 * ((t - 8) / 6);
                }
                return SizedBox(
                  width: 260,
                  height: 260,
                  child: Center(
                    child: Container(
                      width: 240 * scale,
                      height: 240 * scale,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primary.withAlpha(50),
                        border: Border.all(color: scheme.primary, width: 3),
                      ),
                      alignment: Alignment.center,
                      child: Text(label, style: theme.textTheme.titleLarge),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Las ganas son como una ola: suben, llegan a su punto más alto y bajan. '
            'Suelen pasar en 10 a 20 minutos si no las alimentas. Sigue el círculo unas cuantas veces.',
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.4),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          if (letter.isNotEmpty)
            Card(
              color: scheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.mail_outline, size: 18),
                        const SizedBox(width: 8),
                        Text('Una carta tuya, para este momento', style: theme.textTheme.labelLarge),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(letter, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
                  ],
                ),
              ),
            ),
          if (reasons.isNotEmpty)
            Card(
              color: letter.isEmpty ? scheme.primaryContainer : null,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Recuerda por qué empezaste', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 8),
                    for (final r in reasons)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Icon(Icons.favorite, size: 16, color: scheme.primary),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(r, style: theme.textTheme.titleMedium)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (reasons.isEmpty && letter.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.favorite_outline),
                title: const Text('Escribe tus razones'),
                subtitle: const Text('La próxima vez las verás aquí. Puedes hacerlo cuando esto pase.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => ReasonsScreen(state: widget.state)),
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text(_quote, style: theme.textTheme.titleMedium?.copyWith(fontStyle: FontStyle.italic)),
            ),
          ),
          const SizedBox(height: 8),
          _contactCard(theme),
          const SizedBox(height: 12),
          if (widget.state.blocker.isSupported)
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.fitness_center),
              label: const Text('Convierte las ganas en energía: entrena ahora'),
              onPressed: () async {
                await widget.state.registerUrgeDefeated(triggers: const []);
                widget.state.trainNowPending = true;
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          const SizedBox(height: 12),
          Text('O haz una de estas cosas ahora mismo:', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          for (final (emoji, text) in kUrgeActions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Text(emoji, style: const TextStyle(fontSize: 24)),
              title: Text(text),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: kSuccess,
              foregroundColor: Colors.black,
              minimumSize: const Size.fromHeight(56),
            ),
            icon: const Icon(Icons.emoji_events_outlined),
            label: const Text('La tentación pasó'),
            onPressed: () async {
              final triggers = await pickTriggers(context, title: '¡Bien! ¿Qué provocó las ganas?');
              await widget.state.registerUrgeDefeated(triggers: triggers ?? const []);
              if (context.mounted) Navigator.of(context).pop(true);
            },
          ),
        ],
      ),
    );
  }
}
