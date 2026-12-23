import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_shell.dart';
import 'screens/mini_focus_view.dart';
import 'services/desktop_shell.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await AppState.create();
  if (DesktopShell.isDesktop) {
    final shell = DesktopShell.instance;
    // --tray: arrancó con Windows; se queda en la bandeja sin abrir la ventana.
    await shell.init(startHidden: args.contains('--tray'));
    // La primera vez, Focus queda configurado para iniciar con Windows (se puede quitar en Ajustes).
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('win_startup_set') != true) {
      await shell.setLaunchAtStartup(true);
      await prefs.setBool('win_startup_set', true);
    } else if (await shell.isLaunchAtStartup()) {
      // Mantiene la ruta al día (p. ej. tras instalar Focus en Archivos de programa).
      await shell.setLaunchAtStartup(true);
    }
  }
  runApp(FocusApp(state: state));
}

class FocusApp extends StatelessWidget {
  const FocusApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Focus',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // En pantallas anchas (PC) todo va en una columna centrada, como en el teléfono.
      builder: (context, child) {
        final app = ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: child,
            ),
          ),
        );
        if (!DesktopShell.isDesktop) return app;
        // Windows: en modo mini se ve el temporizador flotante; la app sigue viva debajo.
        return ValueListenableBuilder<bool>(
          valueListenable: DesktopShell.instance.mini,
          builder: (context, mini, _) => Stack(
            fit: StackFit.expand,
            children: [
              Offstage(offstage: mini, child: app),
              if (mini) MiniFocusView(focus: state.focus),
            ],
          ),
        );
      },
      home: HomeShell(state: state),
    );
  }
}
