import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/sync_service.dart';
import '../state/app_state.dart';

/// Ajustes → Sincronizar dispositivos.
/// El PC muestra un QR; cada teléfono lo escanea y elige si manda o recibe.
class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key, required this.state});

  final AppState state;

  SyncService get sync => state.sync;

  static String ago(DateTime? t) {
    if (t == null) return 'todavía nunca';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'hace un momento';
    if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
    if (d.inHours < 24) return 'hace ${d.inHours} h';
    return d.inDays == 1 ? 'ayer' : 'hace ${d.inDays} días';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(title: const Text('Sincronizar dispositivos')),
      body: ListenableBuilder(
        listenable: sync,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Tu teléfono principal manda su progreso (racha, historial, razones, ajustes, Mi Rutina, pasos y sueño) '
              'al PC, y los demás teléfonos lo copian. Funciona en el mismo Wi‑Fi, sin cuentas ni servidores: '
              'los datos van cifrados y no salen de tu casa.',
              style: muted,
            ),
            const SizedBox(height: 8),
            Text(
              'Nunca baja la protección: palabras, dominios y apps bloqueadas solo se suman, '
              'y la espera para desactivar no pasa de un dispositivo a otro.',
              style: muted,
            ),
            const SizedBox(height: 16),
            if (state.blocker.isWindows) ..._hub(context, theme) else ..._phone(context, theme, muted),
            if (sync.lastError != null) ...[
              const SizedBox(height: 12),
              Text(sync.lastError!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------- PC ----------------

  List<Widget> _hub(BuildContext context, ThemeData theme) => [
        if (sync.paired)
          Card(
            child: ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Sincronización activa'),
              subtitle: Text('Último progreso del teléfono principal: ${ago(sync.lastSnapshot)}.\n'
                  'Último contacto con un teléfono: ${ago(sync.lastContact)}.'),
              isThreeLine: true,
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.qr_code_2),
          label: Text(sync.paired ? 'Emparejar otro teléfono' : 'Emparejar un teléfono'),
          onPressed: () => _showQr(context),
        ),
        if (sync.paired) ...[
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => _unpair(context), child: const Text('Dejar de sincronizar')),
        ],
      ];

  Future<void> _showQr(BuildContext context) async {
    final code = await sync.hubPairingCode();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Escanéalo con el teléfono'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(data: code, size: 220, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 12),
            const Text(
              'En el teléfono: Focus → Ajustes → Sincronizar dispositivos → Escanear el código del PC.\n'
              'Si Windows pregunta por la red, permite el acceso en redes privadas.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Listo'))],
      ),
    );
  }

  // ---------------- Teléfono ----------------

  List<Widget> _phone(BuildContext context, ThemeData theme, TextStyle? muted) {
    if (!sync.paired) {
      return [
        FilledButton.icon(
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Escanear el código del PC'),
          onPressed: () => _pair(context),
        ),
        const SizedBox(height: 8),
        Text('En el PC: Focus → Ajustes → Sincronizar dispositivos → Emparejar un teléfono.', style: muted),
      ];
    }
    final sender = sync.role == SyncRole.sender;
    return [
      Card(
        child: ListTile(
          leading: Icon(sender ? Icons.upload : Icons.download),
          title: Text(sender ? 'Este es tu teléfono principal' : 'Este teléfono recibe el progreso'),
          subtitle: Text(sender
              ? 'Manda su progreso al PC al abrir y al salir de Focus, y cada 5 minutos mientras está abierto.\n'
                  'Último contacto con el PC: ${ago(sync.lastContact)}.'
              : 'Copia el progreso del teléfono principal al abrir Focus. Lo que cambies aquí se reemplaza '
                  'en la siguiente sincronización.\nProgreso recibido: ${ago(sync.lastSnapshot)}.'),
          isThreeLine: true,
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        icon: sync.busy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.sync),
        label: const Text('Sincronizar ahora'),
        onPressed: sync.busy
            ? null
            : () async {
                final ok = await sync.run();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(ok ? '✅ Sincronizado' : 'No se encontró el PC.')),
                );
              },
      ),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: () => _unpair(context), child: const Text('Dejar de sincronizar')),
    ];
  }

  Future<void> _pair(BuildContext context) async {
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const _ScanPage()));
    if (code == null || !context.mounted) return;
    if (SyncPairing.decode(code) == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ese no es el código de Focus en el PC.')));
      return;
    }
    final role = await showDialog<SyncRole>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('¿Qué hace este teléfono?'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, SyncRole.sender),
            child: const ListTile(
              leading: Icon(Icons.upload),
              title: Text('Manda (es mi teléfono principal)'),
              subtitle: Text('Su progreso pasa al PC y a los demás teléfonos.'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, SyncRole.receiver),
            child: const ListTile(
              leading: Icon(Icons.download),
              title: Text('Recibe'),
              subtitle: Text('Copia el progreso del teléfono principal. Lo de este teléfono se reemplaza.'),
            ),
          ),
        ],
      ),
    );
    if (role == null || !context.mounted) return;
    final ok = await sync.pairWith(code, role);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? '✅ Emparejado con el PC'
          : 'Emparejado, pero no se encontró el PC ahora. Lo intentará solo cuando estén en el mismo Wi‑Fi.'),
    ));
  }

  Future<void> _unpair(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Dejar de sincronizar?'),
        content: const Text('Este dispositivo conserva su progreso actual. Para volver a sincronizar tendrás que emparejarlo otra vez.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Dejar de sincronizar')),
        ],
      ),
    );
    if (ok == true) await sync.unpair();
  }
}

class _ScanPage extends StatefulWidget {
  const _ScanPage();

  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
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
      appBar: AppBar(title: const Text('Código del PC')),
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
