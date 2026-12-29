import 'dart:async';

import 'package:flutter/material.dart';

import '../services/desktop_shell.dart';
import '../state/app_state.dart';
import 'home_screen.dart';
import 'progress_screen.dart';
import 'protection_screen.dart';
import 'sleep_screen.dart';
import 'body_screen.dart';
import 'checkin.dart';
import 'focus_screen.dart';
import 'sos_screen.dart';
import 'update_sheet.dart';
import 'wake_screen.dart';
import 'weekly_screen.dart';
import '../services/sync_service.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.state});

  final AppState state;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  /// Tiempo en segundo plano tras el cual se vuelve a pedir la huella.
  static const _relockAfter = Duration(seconds: 30);

  int _index = 0;
  // Android: huella/PIN. Windows: Windows Hello.
  late bool _locked = widget.state.appLockEnabled && widget.state.blocker.canLock;
  bool _authInProgress = false;
  bool _pendingSos = false;
  String? _pendingCheckIn;
  String? _pendingMessage;
  DateTime? _pausedAt;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    state.blocker.listenLaunchActions(_consumeLaunchAction);
    state.trainNowRequests.addListener(_goToBody);
    state.sleep.addListener(_onSleepChanged);
    if (DesktopShell.isDesktop) {
      DesktopShell.instance.onSos = () {
        if (mounted && !_locked) openSos(context, state);
      };
      DesktopShell.instance.onOpenFocus = () {
        if (!mounted) return;
        Navigator.of(context).popUntil((r) => r.isFirst);
        setState(() => _index = _focusIndex);
      };
      // Sesión en curso al abrir Focus (p. ej. tras reiniciar): vuelve el temporizador flotante.
      if (state.focus.active && state.focus.miniOnStart) {
        WidgetsBinding.instance.addPostFrameCallback((_) => DesktopShell.instance.showMini());
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_locked) _unlock();
      _consumeLaunchAction();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    state.trainNowRequests.removeListener(_goToBody);
    state.sleep.removeListener(_onSleepChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    // En Windows, minimizar la ventana es "hidden".
    if (lifecycle == AppLifecycleState.paused || lifecycle == AppLifecycleState.hidden) {
      // El teléfono principal manda lo último al salir de Focus.
      if (_pausedAt == null && state.sync.role == SyncRole.sender) state.sync.run();
      _pausedAt ??= DateTime.now();
    } else if (lifecycle == AppLifecycleState.resumed) {
      state.refreshStatus();
      state.refreshInsights();
      state.sleep.refresh();
      state.steps.refresh();
      state.sync.run();
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (state.appLockEnabled && state.blocker.canLock && pausedAt != null && DateTime.now().difference(pausedAt) > _relockAfter) {
        setState(() => _locked = true);
        _unlock();
      }
      _consumeLaunchAction();
    }
  }

  Future<void> _consumeLaunchAction() async {
    final action = await state.blocker.consumeLaunchAction();
    if (action == null || !mounted) return;
    // Windows: al tocar una notificación, Focus sale de la bandeja.
    if (DesktopShell.isDesktop) await DesktopShell.instance.show();
    if (!mounted) return;
    if (action == 'checkin_morning' || action == 'checkin_evening') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => _index = 0);
      if (_locked) {
        _pendingCheckIn = action;
      } else {
        _openCheckIn(action);
      }
      return;
    }
    if (action == 'update') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => _index = 0);
      if (_locked) {
        _pendingCheckIn = action; // se abre al desbloquear
      } else {
        _openCheckIn(action);
      }
      return;
    }
    if (action == 'weekly') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => _index = 2);
      if (_locked) {
        _pendingCheckIn = action; // se abre al desbloquear
      } else {
        _openCheckIn(action);
      }
      return;
    }
    if (action == 'wake') {
      await state.sleep.refresh(); // la pantalla de la alarma aparece sola
      return;
    }
    if (action == 'sleep') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => _index = 0);
      if (!_locked) Navigator.of(context).push(MaterialPageRoute(builder: (_) => SleepScreen(state: state)));
      return;
    }
    if (action == 'focus') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      if (_withFocus) setState(() => _index = _focusIndex);
      return;
    }
    if (action == 'protection' || action == 'cancel_disable') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => _index = 1);
      if (action == 'cancel_disable' && state.disablePending) {
        await state.cancelDisable();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('¡Gran decisión! La protección sigue activa y cuenta como tentación superada.')),
        );
      }
      return;
    }
    String? message;
    if (action.startsWith('blocked:')) {
      message = action.substring('blocked:'.length);
      unawaited(state.refreshStatus());
    } else if (action != 'sos') {
      return;
    }
    // Si ya hay un SOS abierto, lo cerramos para mostrar el nuevo.
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (_locked) {
      _pendingSos = true; // se abrirá al desbloquear
      _pendingMessage = message;
    } else {
      openSos(context, state, blockedMessage: message);
    }
  }

  Future<void> _unlock() async {
    if (_authInProgress) return;
    _authInProgress = true;
    final ok = await state.blocker.authenticate('Desbloquea para ver tu racha');
    _authInProgress = false;
    if (!ok || !mounted) return;
    setState(() => _locked = false);
    if (_pendingCheckIn != null) {
      _openCheckIn(_pendingCheckIn!);
      _pendingCheckIn = null;
    }
    if (_pendingSos) {
      _pendingSos = false;
      openSos(context, state, blockedMessage: _pendingMessage);
      _pendingMessage = null;
    }
  }

  bool get _withFocus => state.blocker.isWindows || state.blocker.isSupported;

  /// Pestaña de Enfoque: después de Cuerpo en el teléfono.
  int get _focusIndex => state.blocker.isSupported ? 4 : 3;

  void _goToBody() {
    if (mounted) setState(() => _index = 3);
  }

  void _openCheckIn(String action) {
    if (action == 'update') {
      checkUpdatesManually(context, state);
    } else if (action == 'weekly') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => WeeklyScreen(state: state)));
    } else if (action == 'checkin_morning') {
      showMorningCheckIn(context, state);
    } else {
      showEveningCheckIn(context, state);
    }
  }

  String? _lastRinging;

  /// Al apagar la alarma, un mensaje de buenos días.
  void _onSleepChanged() {
    final now = state.sleep.ringing;
    final before = _lastRinging;
    _lastRinging = now;
    if (before == now || !mounted) return;
    // Cierra lo que esté abierto encima para que se vea la alarma.
    if (now != null) Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {});
    if (now != null) return;
    final text = before == 'wake'
        ? '☀️ ¡Buenos días! En 5 minutos te preguntaré si sigues despierto.'
        : before == 'check'
            ? '¡Buen día! Mañana cumplida.'
            : null;
    if (text != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // El despertador va por encima de todo, también del bloqueo con huella.
    if (state.sleep.ringing != null) return WakeScreen(state: state);
    if (_locked) return _LockView(onUnlock: _unlock);

    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final showBadge = state.status.isSupported && !state.status.isActive;
        // Cuerpo (Mi Rutina) solo en el teléfono; Enfoque en los dos.
        final withBody = state.blocker.isSupported;
        final withFocus = _withFocus;
        final index = (withBody || withFocus) ? _index : _index.clamp(0, 2);
        return PopScope(
          canPop: _index == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(() => _index = 0);
          },
          child: Scaffold(
          body: IndexedStack(
            index: index,
            children: [
              ListenableBuilder(
                listenable: state.clock,
                builder: (context, _) => HomeScreen(
                  state: state,
                  onOpenProtection: () => setState(() => _index = 1),
                  onOpenBody: () => setState(() => _index = 3),
                ),
              ),
              ListenableBuilder(
                listenable: state.clock,
                builder: (context, _) => ProtectionScreen(state: state),
              ),
              ProgressScreen(state: state),
              if (withBody) BodyScreen(state: state),
              if (withFocus) FocusScreen(state: state),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.local_fire_department_outlined),
                selectedIcon: Icon(Icons.local_fire_department),
                label: 'Racha',
              ),
              NavigationDestination(
                icon: Badge(isLabelVisible: showBadge, child: const Icon(Icons.shield_outlined)),
                selectedIcon: Badge(isLabelVisible: showBadge, child: const Icon(Icons.shield)),
                label: 'Protección',
              ),
              const NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights),
                label: 'Progreso',
              ),
              if (withBody)
                const NavigationDestination(
                  icon: Icon(Icons.fitness_center_outlined),
                  selectedIcon: Icon(Icons.fitness_center),
                  label: 'Cuerpo',
                ),
              if (withFocus)
                NavigationDestination(
                  icon: ListenableBuilder(
                    listenable: state.focus,
                    builder: (context, _) => Badge(
                      isLabelVisible: state.focus.active,
                      smallSize: 8,
                      child: const Icon(Icons.center_focus_strong_outlined),
                    ),
                  ),
                  selectedIcon: const Icon(Icons.center_focus_strong),
                  label: 'Enfoque',
                ),
            ],
          ),
        ),
        );
      },
    );
  }
}

class _LockView extends StatelessWidget {
  const _LockView({required this.onUnlock});

  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text('Focus está bloqueado', style: theme.textTheme.titleLarge),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.fingerprint),
                label: const Text('Desbloquear'),
                onPressed: onUnlock,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
