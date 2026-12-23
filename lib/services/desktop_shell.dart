// La API "legacy" de tray_manager / window_manager sigue soportada y es más
// sencilla; los paquetes la marcan como antigua hasta su próxima versión mayor.
// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

/// Windows: Focus vive en la bandeja del sistema (junto al reloj).
///
/// - Clic en el icono: la ventana se despliega abajo a la derecha, como los
///   paneles de Windows, y se esconde al hacer clic fuera.
/// - Clic derecho: Abrir, SOS y Salir.
/// - Cerrar la ventana la esconde (los recordatorios siguen funcionando).
/// - Arranca con Windows en segundo plano (`--tray`), si el usuario lo deja activo.
/// - Modo mini: durante una sesión de concentración, la ventana se vuelve un
///   temporizador pequeño, siempre visible y arrastrable (ver MiniFocusView).
class DesktopShell with TrayListener, WindowListener {
  DesktopShell._();

  static final DesktopShell instance = DesktopShell._();

  static bool get isDesktop => !kIsWeb && Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST');

  static const _size = Size(420, 760);
  static const _minSize = Size(380, 560);
  static const miniSize = Size(272, 92);
  static const _margin = 12.0;
  static const _runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _runValue = 'Focus';

  /// Diálogos del sistema abiertos (archivos, Windows Hello, permiso de
  /// administrador): mientras haya alguno, perder el foco no esconde Focus.
  int _hold = 0;
  bool _quitting = false;
  DateTime? _hiddenByBlurAt;

  /// Lo asigna la app para abrir el SOS desde el menú de la bandeja.
  VoidCallback? onSos;

  /// Lo asigna la app para ir a la pestaña Enfoque al salir del modo mini.
  VoidCallback? onOpenFocus;

  /// La ventana está en modo mini (temporizador flotante).
  final ValueNotifier<bool> mini = ValueNotifier(false);

  /// Dónde dejó la persona el temporizador (solo mientras Focus está abierto,
  /// para que nunca aparezca fuera de la pantalla si cambian los monitores).
  Offset? _miniPosition;
  bool _switching = false;

  /// Convierte la ventana en el temporizador flotante, sin quitar el foco a lo que estás haciendo.
  Future<void> showMini() async {
    if (!isDesktop || mini.value) return;
    _switching = true;
    try {
      mini.value = true;
      await windowManager.hide();
      await windowManager.setMinimumSize(const Size(200, 70));
      await windowManager.setSize(miniSize);
      await windowManager.setResizable(false);
      await windowManager.setAlwaysOnTop(true);
      var pos = _miniPosition;
      if (pos == null) {
        final corner = await calcWindowPosition(miniSize, Alignment.bottomRight);
        pos = Offset(corner.dx - _margin, corner.dy - _margin);
      }
      await windowManager.setPosition(pos);
      await windowManager.show(inactive: true);
    } catch (_) {
    } finally {
      _switching = false;
    }
  }

  /// Sale del modo mini. Con [openFull], abre Focus completo en la pestaña Enfoque.
  Future<void> closeMini({bool openFull = false}) async {
    if (!mini.value) return;
    _switching = true;
    try {
      try {
        _miniPosition = await windowManager.getPosition();
      } catch (_) {}
      await windowManager.hide();
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setResizable(true);
      await windowManager.setSize(_size);
      await windowManager.setMinimumSize(_minSize);
      mini.value = false;
    } catch (_) {
      mini.value = false;
    } finally {
      _switching = false;
    }
    if (openFull) {
      await show();
      onOpenFocus?.call();
    }
  }

  String _tooltip = 'Focus';

  /// Texto al pasar el ratón por el icono de la bandeja (p. ej. el tiempo de concentración).
  Future<void> setTooltip(String text) async {
    if (!isDesktop || text == _tooltip) return;
    _tooltip = text;
    try {
      await trayManager.setToolTip(text);
    } catch (_) {}
  }

  Future<void> init({required bool startHidden}) async {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: _size,
        minimumSize: _minSize,
        skipTaskbar: true,
        title: 'Focus',
        titleBarStyle: TitleBarStyle.hidden,
      ),
      () async {
        if (!startHidden) await show();
      },
    );
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);

    try {
      await trayManager.setIcon('assets/icons/tray.ico');
      await trayManager.setToolTip('Focus');
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'open', label: 'Abrir Focus'),
            MenuItem(key: 'sos', label: 'SOS · Tengo ganas'),
            MenuItem.separator(),
            MenuItem(key: 'quit', label: 'Salir de Focus'),
          ],
        ),
      );
      trayManager.addListener(this);
    } catch (_) {
      // Sin icono en la bandeja, que la ventana al menos sea visible.
      await show();
    }
  }

  /// Muestra la ventana abajo a la derecha de la pantalla donde está el cursor.
  Future<void> show() async {
    if (mini.value) {
      await closeMini(openFull: true);
      return;
    }
    try {
      final size = await windowManager.getSize();
      final corner = await calcWindowPosition(size, Alignment.bottomRight);
      await windowManager.setPosition(Offset(corner.dx - _margin, corner.dy - _margin));
    } catch (_) {}
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> hide() => windowManager.hide();

  /// Para arrastrar el temporizador flotante.
  Future<void> startDragging() => windowManager.startDragging();

  Future<void> _toggle() async {
    // El clic en el icono quita el foco a la ventana (y la esconde) justo antes:
    // ese mismo clic no debe volver a abrirla.
    final hiddenAt = _hiddenByBlurAt;
    if (hiddenAt != null && DateTime.now().difference(hiddenAt) < const Duration(milliseconds: 400)) return;
    // Con el temporizador flotante, el clic en el icono abre Focus completo.
    if (mini.value) {
      await closeMini(openFull: true);
      return;
    }
    if (await windowManager.isVisible()) {
      await hide();
    } else {
      await show();
    }
  }

  /// Ejecuta [action] (que abre un diálogo del sistema) sin que Focus se esconda.
  Future<T> keepOpen<T>(Future<T> Function() action) async {
    _hold++;
    try {
      return await action();
    } finally {
      // Margen para que el foco vuelva a Focus antes de reactivar el autoesconder.
      Future<void>.delayed(const Duration(milliseconds: 600), () => _hold--);
    }
  }

  Future<void> quit() async {
    _quitting = true;
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  // ---------------- Iniciar con Windows ----------------

  Future<bool> isLaunchAtStartup() async {
    try {
      final r = await Process.run('reg.exe', ['query', _runKey, '/v', _runValue]);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> setLaunchAtStartup(bool enabled) async {
    try {
      if (enabled) {
        await Process.run('reg.exe', [
          'add', _runKey, '/v', _runValue, '/t', 'REG_SZ', //
          '/d', '"${Platform.resolvedExecutable}" --tray', '/f',
        ]);
      } else {
        await Process.run('reg.exe', ['delete', _runKey, '/v', _runValue, '/f']);
      }
    } catch (_) {}
  }

  // ---------------- Eventos ----------------

  @override
  void onTrayIconMouseDown() => _toggle();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'open':
        show();
      case 'sos':
        show().then((_) => onSos?.call());
      case 'quit':
        quit();
    }
  }

  @override
  void onWindowClose() {
    if (_quitting) return;
    if (mini.value) {
      closeMini();
    } else {
      hide();
    }
  }

  @override
  void onWindowBlur() {
    // El temporizador flotante se queda visible aunque uses otras ventanas.
    if (_hold > 0 || _quitting || mini.value || _switching) return;
    _hiddenByBlurAt = DateTime.now();
    hide();
  }
}
