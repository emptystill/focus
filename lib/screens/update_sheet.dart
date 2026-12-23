import 'dart:async';

import 'package:flutter/material.dart';

import '../services/updater.dart';
import '../state/app_state.dart';
import '../version.dart';

/// Muestra la versión nueva y la descarga e instala.
Future<void> showUpdateSheet(BuildContext context, AppState state, UpdateInfo info) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _UpdateSheet(state: state, info: info),
  );
}

/// Busca actualizaciones a mano (desde Ajustes) y muestra el resultado.
Future<void> checkUpdatesManually(BuildContext context, AppState state) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Buscando actualizaciones…'), duration: Duration(seconds: 2)));
  UpdateInfo? info;
  try {
    info = await state.checkForUpdates();
  } catch (_) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('No se pudo conectar con GitHub. Revisa tu conexión.')));
    return;
  }
  messenger.hideCurrentSnackBar();
  if (!context.mounted) return;
  if (info == null) {
    messenger.showSnackBar(const SnackBar(content: Text('Ya tienes la última versión ($kAppVersion).')));
  } else {
    await showUpdateSheet(context, state, info);
  }
}

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet({required this.state, required this.info});

  final AppState state;
  final UpdateInfo info;

  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> with WidgetsBindingObserver {
  bool _busy = false;
  double? _progress;
  String? _error;
  bool _needsPermission = false;
  bool _waitingInstall = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver del ajuste de permisos, se reintenta solo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && _needsPermission) {
      _needsPermission = false;
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    final blocker = widget.state.blocker;
    setState(() {
      _busy = true;
      _error = null;
      _progress = null;
    });
    try {
      if (!await blocker.canInstallUpdates()) {
        setState(() {
          _busy = false;
          _needsPermission = true;
        });
        await blocker.openInstallSettings();
        return;
      }
      final file = await Updater.download(widget.info, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      setState(() => _waitingInstall = true);
      await blocker.installUpdate(file.path);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _friendly(e);
        _waitingInstall = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('no coincide')) return 'El archivo descargado no coincide con el publicado. Inténtalo de nuevo.';
    if (s.contains('SocketException') || s.contains('HttpException') || s.contains('incompleta')) {
      return 'Se cortó la descarga. Revisa tu conexión e inténtalo de nuevo.';
    }
    return 'No se pudo actualizar: $s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = widget.info;
    final isWindows = widget.state.blocker.isWindows;
    final sizeMb = info.size > 0 ? ' · ${(info.size / (1024 * 1024)).toStringAsFixed(0)} MB' : '';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('🚀 Focus ${info.version}', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                'Tienes la $kAppVersion$sizeMb',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (info.notes.isNotEmpty) ...[
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(child: Text(info.notes, style: theme.textTheme.bodyMedium)),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                isWindows
                    ? 'Focus se cerrará, Windows pedirá permiso de administrador y se volverá a abrir al terminar. '
                        'Tu racha y tus ajustes se mantienen.'
                    : 'Android te pedirá confirmar la actualización. Tu racha, tus ajustes y la protección se mantienen.',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (_needsPermission) ...[
                const SizedBox(height: 12),
                Text(
                  'Activa "Permitir de esta fuente" para Focus y vuelve aquí: la actualización seguirá sola.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 16),
              if (_busy && !_waitingInstall) ...[
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 8),
                Text(
                  _progress == null ? 'Descargando…' : 'Descargando… ${(_progress! * 100).toStringAsFixed(0)} %',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ] else if (_waitingInstall)
                Text(
                  isWindows ? 'Abriendo el instalador…' : 'Confirma la actualización en la ventana de Android.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                )
              else
                FilledButton.icon(
                  icon: const Icon(Icons.system_update),
                  label: Text(_error == null ? 'Actualizar ahora' : 'Reintentar'),
                  onPressed: _start,
                ),
              if (_waitingInstall && !isWindows) ...[
                const SizedBox(height: 8),
                TextButton(onPressed: _start, child: const Text('No apareció la ventana: reintentar')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
