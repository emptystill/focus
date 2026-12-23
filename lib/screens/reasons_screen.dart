import 'package:flutter/material.dart';

import '../state/app_state.dart';

const _maxReasons = 7;

const _suggestions = [
  'Quiero tener la mente clara y enfocada',
  'Quiero respetarme a mí mismo',
  'Quiero estar presente con las personas que quiero',
  'Quiero recuperar mi tiempo y mi energía',
  'Quiero ser alguien de quien me sienta orgulloso',
  'Quiero relaciones reales, no pantallas',
];

/// "Mis razones": por qué haces esto y una carta a ti mismo.
/// Aparecen en el inicio (una cada día) y en el SOS (todas).
class ReasonsScreen extends StatelessWidget {
  const ReasonsScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final theme = Theme.of(context);
        final reasons = state.reasons;
        final unused = _suggestions.where((s) => !reasons.contains(s)).toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Mis razones')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                'Escribe por qué haces esto, con tus palabras. Cuando llegue la tentación, '
                'Focus te las mostrará en el SOS: leer tus propias razones pesa más que cualquier frase.',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4),
              ),
              const SizedBox(height: 16),
              _section(theme, 'Mis razones'),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < reasons.length; i++)
                      ListTile(
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Text('${i + 1}', style: theme.textTheme.labelMedium),
                        ),
                        title: Text(reasons[i]),
                        onTap: () => _edit(context, index: i),
                        trailing: IconButton(
                          tooltip: 'Quitar',
                          icon: const Icon(Icons.close),
                          onPressed: () => state.setReasons([...reasons]..removeAt(i)),
                        ),
                      ),
                    if (reasons.length < _maxReasons)
                      ListTile(
                        leading: const Icon(Icons.add),
                        title: Text(reasons.isEmpty ? 'Escribe tu primera razón' : 'Añadir otra razón'),
                        onTap: () => _edit(context),
                      ),
                  ],
                ),
              ),
              if (unused.isNotEmpty && reasons.length < _maxReasons) ...[
                const SizedBox(height: 8),
                Text('¿Te identificas con alguna? Tócala para añadirla:', style: theme.textTheme.bodySmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in unused)
                      ActionChip(label: Text(s), onPressed: () => state.setReasons([...reasons, s])),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              _section(theme, 'Carta a mí mismo'),
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => _LetterEditor(state: state)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.mail_outline),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            state.letter.isEmpty
                                ? 'Escríbele al "tú" que va a estar a punto de caer. '
                                    '¿Qué necesita oír en ese momento? Lo leerás en el SOS.'
                                : state.letter,
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                            style: state.letter.isEmpty
                                ? theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)
                                : theme.textTheme.bodyLarge?.copyWith(height: 1.4),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.edit_outlined),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _section(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
        child: Text(text, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
      );

  Future<void> _edit(BuildContext context, {int? index}) async {
    final controller = TextEditingController(text: index == null ? '' : state.reasons[index]);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(index == null ? 'Nueva razón' : 'Editar razón'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ej.: Quiero mirar a mi pareja a los ojos sin culpa.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Guardar')),
        ],
      ),
    );
    if (result == null || result.trim().isEmpty) return;
    final list = [...state.reasons];
    if (index == null) {
      list.add(result);
    } else {
      list[index] = result;
    }
    await state.setReasons(list);
  }
}

class _LetterEditor extends StatefulWidget {
  const _LetterEditor({required this.state});

  final AppState state;

  @override
  State<_LetterEditor> createState() => _LetterEditorState();
}

class _LetterEditorState extends State<_LetterEditor> {
  late final TextEditingController _controller = TextEditingController(text: widget.state.letter);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.state.setLetter(_controller.text);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Carta a mí mismo'),
        actions: [TextButton(onPressed: _save, child: const Text('Guardar'))],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: TextField(
          controller: _controller,
          autofocus: true,
          expands: true,
          maxLines: null,
          textAlignVertical: TextAlignVertical.top,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Oye, sé que ahora mismo sientes muchas ganas. Antes de hacer nada, recuerda…',
          ),
        ),
      ),
    );
  }
}
