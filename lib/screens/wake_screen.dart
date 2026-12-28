import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../state/app_state.dart';
import '../utils/format.dart';

/// Pantalla del despertador: solo se apaga escaneando tu QR (o con el código
/// de respaldo impreso debajo). Después, "¿sigues despierto?".
class WakeScreen extends StatefulWidget {
  const WakeScreen({super.key, required this.state});

  final AppState state;

  @override
  State<WakeScreen> createState() => _WakeScreenState();
}

class _WakeScreenState extends State<WakeScreen> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Por si la alarma se apagó sola (30 min) o empezó la pregunta.
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => widget.state.sleep.refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sleep = widget.state.sleep;
    return PopScope(
      canPop: false,
      child: ListenableBuilder(
        listenable: sleep,
        builder: (context, _) => sleep.ringing == 'check'
            ? _CheckView(onConfirm: sleep.confirmAwake)
            : _ScanView(state: widget.state),
      ),
    );
  }
}

class _ScanView extends StatefulWidget {
  const _ScanView({required this.state});

  final AppState state;

  @override
  State<_ScanView> createState() => _ScanViewState();
}

class _ScanViewState extends State<_ScanView> {
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool _busy = false;
  String? _error;
  bool _typing = false;
  final _text = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit(String code) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await widget.state.sleep.submitCode(code);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : 'Ese no es tu código. Busca el QR que imprimiste.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(formatMinutes(now.hour * 60 + now.minute),
                  textAlign: TextAlign.center, style: theme.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('⏰ ¡Hora de levantarte!', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                'Ve hasta tu código QR y escanéalo para apagar la alarma.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _typing
                    ? _backupField(theme)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: MobileScanner(
                          controller: _controller,
                          onDetect: (capture) {
                            for (final b in capture.barcodes) {
                              final v = b.rawValue;
                              if (v != null && v.isNotEmpty) {
                                _submit(v);
                                return;
                              }
                            }
                          },
                          errorBuilder: (context, error) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'No se pudo abrir la cámara. Escribe el código de respaldo que está debajo del QR.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
                ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() {
                  _typing = !_typing;
                  _error = null;
                }),
                child: Text(_typing ? 'Volver a escanear' : 'Escribir el código de respaldo'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _backupField(ThemeData theme) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('El código de 8 letras impreso debajo de tu QR.', textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
            decoration: const InputDecoration(hintText: 'XXXX-XXXX'),
            onSubmitted: _submit,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : () => _submit(_text.text), child: const Text('Apagar la alarma')),
        ],
      );
}

class _CheckView extends StatelessWidget {
  const _CheckView({required this.onConfirm});

  final Future<void> Function() onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('☀️', textAlign: TextAlign.center, style: TextStyle(fontSize: 64)),
              const SizedBox(height: 12),
              Text('¿Sigues despierto?', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'Solo para asegurarnos de que no volviste a la cama.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 32),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                onPressed: onConfirm,
                child: const Text('Estoy despierto'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
