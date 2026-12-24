import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/focus_presets.dart';
import '../services/blocker_service.dart';
import '../services/desktop_shell.dart';

const kFocusDoneTitle = '🎉 ¡Sesión completada!';
const kFocusDoneBody = 'Buen trabajo. Tómate un respiro: te lo ganaste.';

/// Tiempo fijo, Pomodoro (bloques de 25 min con descansos) o sin límite.
enum FocusMode { timer, pomodoro, open }

class FocusPhase {
  FocusPhase({required this.work, required this.start, required this.end});

  final bool work;
  DateTime start;

  /// null = sin límite (modo "sin límite").
  DateTime? end;

  Map<String, dynamic> toJson() => {'w': work, 's': start.toIso8601String(), 'e': end?.toIso8601String()};

  factory FocusPhase.fromJson(Map<String, dynamic> j) => FocusPhase(
        work: j['w'] as bool,
        start: DateTime.parse(j['s'] as String),
        end: j['e'] == null ? null : DateTime.parse(j['e'] as String),
      );
}

class FocusSession {
  FocusSession({
    required this.id,
    required this.mode,
    required this.strict,
    required this.phases,
    required this.domains,
    required this.allow,
    required this.apps,
    required this.startedAt,
    this.paths = const [],
    this.pathExceptions = const [],
    this.packages = const [],
    this.games = false,
    this.pausedAt,
    this.pausedUntil,
    this.plannedPause = Duration.zero,
    this.remainingAtPause,
    this.focusedSeconds = 0,
  });

  final String id;
  final FocusMode mode;
  final bool strict;
  final List<FocusPhase> phases;
  final List<String> domains;
  final List<String> allow;
  final List<String> apps;
  final List<String> paths;
  final List<String> pathExceptions;

  /// Android: apps bloqueadas (paquetes) y si se bloquean todos los juegos.
  final List<String> packages;
  final bool games;
  final DateTime startedAt;

  DateTime? pausedAt;

  /// Fin previsto de la pausa (null = hasta que la reanudes; solo en sesiones normales).
  DateTime? pausedUntil;

  /// Tiempo ya sumado al final de la sesión por la pausa actual.
  Duration plannedPause;
  Duration? remainingAtPause;
  double focusedSeconds;

  int get workBlocks => phases.where((p) => p.work).length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'mode': mode.name,
        'strict': strict,
        'phases': [for (final p in phases) p.toJson()],
        'domains': domains,
        'allow': allow,
        'apps': apps,
        'paths': paths,
        'pathExceptions': pathExceptions,
        'packages': packages,
        'games': games,
        'startedAt': startedAt.toIso8601String(),
        'pausedAt': pausedAt?.toIso8601String(),
        'pausedUntil': pausedUntil?.toIso8601String(),
        'plannedPause': plannedPause.inSeconds,
        'remainingAtPause': remainingAtPause?.inSeconds,
        'focused': focusedSeconds,
      };

  factory FocusSession.fromJson(Map<String, dynamic> j) {
    DateTime? d(String k) => j[k] == null ? null : DateTime.tryParse(j[k] as String);
    List<String> l(String k) => [for (final v in (j[k] as List<dynamic>? ?? const [])) v as String];
    return FocusSession(
      id: j['id'] as String,
      mode: FocusMode.values.byName(j['mode'] as String),
      strict: j['strict'] as bool? ?? false,
      phases: [for (final p in j['phases'] as List<dynamic>) FocusPhase.fromJson(p as Map<String, dynamic>)],
      domains: l('domains'),
      allow: l('allow'),
      apps: l('apps'),
      paths: l('paths'),
      pathExceptions: l('pathExceptions'),
      packages: l('packages'),
      games: j['games'] as bool? ?? false,
      startedAt: d('startedAt') ?? DateTime.now(),
      pausedAt: d('pausedAt'),
      pausedUntil: d('pausedUntil'),
      plannedPause: Duration(seconds: (j['plannedPause'] as num?)?.toInt() ?? 0),
      remainingAtPause: j['remainingAtPause'] == null ? null : Duration(seconds: (j['remainingAtPause'] as num).toInt()),
      focusedSeconds: (j['focused'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Modo concentración. Windows: Focus Guard bloquea los sitios y cierra las apps
/// (Get-FocusSession en guard.ps1). Android: la VPN y el escudo de accesibilidad
/// (FocusMode.kt), que reciben todas las ventanas de trabajo y siguen solos.
class FocusController extends ChangeNotifier {
  FocusController(this._prefs, this._blocker) {
    _load();
  }

  final SharedPreferences _prefs;
  final BlockerService _blocker;

  static const maxStrictPause = Duration(minutes: 30);
  static const pomodoroWork = Duration(minutes: 25);
  static const pomodoroBreak = Duration(minutes: 5);
  static const pomodoroLongBreak = Duration(minutes: 15);

  static const _kSession = 'focus_session';
  static const _kGroups = 'focus_groups';
  static const _kDomains = 'focus_custom_domains';
  static const _kApps = 'focus_custom_apps';
  static const _kHistory = 'focus_history';
  static const _kLast = 'focus_last';
  static const _kMini = 'focus_mini';
  static const _kAlarm = 'focus_alarm';
  static const _kAlarmSound = 'focus_alarm_sound';

  /// Windows: alarma elegida (1–10). En Android el tono lo guarda el teléfono.
  int get windowsAlarmSound => (_prefs.getInt(_kAlarmSound) ?? 1).clamp(1, 10);

  Future<void> setWindowsAlarmSound(int n) async {
    await _prefs.setInt(_kAlarmSound, n.clamp(1, 10));
    _blocker.setWindowsAlarmSound(windowsAlarmSound);
    notifyListeners();
    if (session != null) await _syncNotices(); // el aviso programado usa el sonido nuevo
  }

  /// Sonar una alarma al terminar la sesión (Windows y Android).
  bool get alarmOnEnd => _prefs.getBool(_kAlarm) ?? true;

  Future<void> setAlarmOnEnd(bool value) async {
    await _prefs.setBool(_kAlarm, value);
    notifyListeners();
    if (session != null) {
      await _syncGuard();
      await _syncNotices();
    }
  }

  /// Abrir el temporizador flotante al empezar una sesión.
  bool get miniOnStart => _prefs.getBool(_kMini) ?? true;

  Future<void> setMiniOnStart(bool value) async {
    await _prefs.setBool(_kMini, value);
    notifyListeners();
  }

  /// Grupos activados (por defecto, todos).
  Set<String> groups = {for (final g in kFocusGroups) g.id};
  List<String> customDomains = [];

  /// Programas propios: .exe (Windows) o paquete (Android) → nombre visible.
  Map<String, String> customApps = {};

  /// Minutos de concentración por día ('2026-12-23' → 95).
  Map<String, int> history = {};

  FocusMode lastMode = FocusMode.timer;
  int lastMinutes = 50;
  int lastCycles = 4;
  bool lastStrict = false;

  FocusSession? session;

  /// Resultado de la última sesión terminada, para felicitar en pantalla.
  ({int minutes, bool completed})? lastResult;

  Timer? _timer;
  DateTime _lastTick = DateTime.now();
  int _lastPhase = -1;
  int _ticks = 0;
  String? _lastGuardJson;
  bool _disposed = false;

  // ---------------------------------------------------------------- lectura

  void _load() {
    _blocker.setWindowsAlarmSound(windowsAlarmSound);
    groups = (_prefs.getStringList(_kGroups) ?? [for (final g in kFocusGroups) g.id]).toSet();
    customDomains = _prefs.getStringList(_kDomains) ?? [];
    try {
      customApps = (jsonDecode(_prefs.getString(_kApps) ?? '{}') as Map<String, dynamic>).cast<String, String>();
    } catch (_) {
      customApps = {};
    }
    try {
      history = (jsonDecode(_prefs.getString(_kHistory) ?? '{}') as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      history = {};
    }
    try {
      final last = jsonDecode(_prefs.getString(_kLast) ?? '{}') as Map<String, dynamic>;
      lastMode = FocusMode.values.asNameMap()[last['mode']] ?? FocusMode.timer;
      lastMinutes = (last['minutes'] as num?)?.toInt() ?? 50;
      lastCycles = (last['cycles'] as num?)?.toInt() ?? 4;
      lastStrict = last['strict'] as bool? ?? false;
    } catch (_) {}
    final raw = _prefs.getString(_kSession);
    if (raw != null) {
      try {
        session = FocusSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        session = null;
      }
    }
    if (session != null) {
      _startTimer();
      unawaited(_tick());
    } else {
      // Por si quedó una sesión en el guardián (p. ej. tras restaurar una copia).
      unawaited(_syncGuard());
    }
  }

  // ---------------------------------------------------------------- consultas

  bool get active => session != null;
  bool get paused => session?.pausedAt != null;

  int get phaseIndex {
    final s = session;
    if (s == null) return -1;
    final now = DateTime.now();
    for (var i = 0; i < s.phases.length; i++) {
      final end = s.phases[i].end;
      if (end == null || end.isAfter(now)) return i;
    }
    return s.phases.length;
  }

  FocusPhase? get phase {
    final s = session;
    final i = phaseIndex;
    if (s == null || i < 0 || i >= s.phases.length) return null;
    return s.phases[i];
  }

  bool get onBreak => phase != null && !phase!.work;

  /// Bloque de trabajo actual (1, 2, 3…) en Pomodoro.
  int get workBlock {
    final s = session;
    if (s == null) return 0;
    final i = phaseIndex.clamp(0, s.phases.length - 1);
    return s.phases.take(i + 1).where((p) => p.work).length;
  }

  /// Tiempo que falta de la fase actual (null = sin límite).
  Duration? get remaining {
    final s = session;
    final p = phase;
    if (s == null || p == null || p.end == null) return null;
    if (s.pausedAt != null) return s.remainingAtPause;
    final r = p.end!.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  /// Duración total de la fase actual (para el anillo de progreso).
  Duration? get phaseLength {
    final p = phase;
    if (p == null || p.end == null) return null;
    return p.end!.difference(p.start) - (session?.plannedPause ?? Duration.zero);
  }

  Duration get elapsedFocus => Duration(seconds: (session?.focusedSeconds ?? 0).round());

  /// Tiempo que queda de pausa (null = sin límite).
  Duration? get pauseLeft {
    final u = session?.pausedUntil;
    if (u == null) return null;
    final r = u.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  bool get canStop => session != null && !session!.strict;

  /// Hora a la que termina la sesión completa (null = sin límite).
  DateTime? get sessionEnd => session?.phases.last.end;

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  int get todayMinutes {
    var m = history[dayKey(DateTime.now())] ?? 0;
    if (session != null && dayKey(session!.startedAt) == dayKey(DateTime.now())) m += elapsedFocus.inMinutes;
    return m;
  }

  int get weekMinutes {
    final now = DateTime.now();
    var total = session != null ? elapsedFocus.inMinutes : 0;
    for (var i = 0; i < 7; i++) {
      total += history[dayKey(DateTime(now.year, now.month, now.day - i))] ?? 0;
    }
    return total;
  }

  /// Lo que se bloqueará con la configuración actual.
  ({
    List<String> domains,
    List<String> allow,
    Map<String, String> apps,
    List<String> paths,
    List<String> pathExceptions,
    List<String> packages,
    bool games,
  }) get blockList {
    final domains = <String>{};
    final allow = <String>{};
    final apps = <String, String>{};
    final paths = <String>{};
    final except = <String>{};
    final packages = <String>{};
    var games = false;
    for (final g in kFocusGroups) {
      if (!groups.contains(g.id)) continue;
      packages.addAll(g.packages);
      games = games || g.games;
      domains.addAll(g.domains);
      allow.addAll(g.allow);
      apps.addAll(g.apps);
      paths.addAll(g.paths);
      except.addAll(g.pathExceptions);
    }
    domains.addAll(customDomains);
    apps.addAll(customApps);
    packages.addAll(customApps.keys);
    return (
      domains: domains.toList(),
      allow: allow.toList(),
      apps: apps,
      paths: paths.toList(),
      pathExceptions: except.toList(),
      packages: packages.toList(),
      games: games,
    );
  }

  /// No se pudo pasar la sesión al guardián (se reintenta cada 30 s).
  bool guardWriteFailed = false;

  // ---------------------------------------------------------------- ajustes

  Future<void> setGroup(String id, bool on) async {
    if (session != null) return; // no se cambia a mitad de sesión
    groups = on ? {...groups, id} : ({...groups}..remove(id));
    await _prefs.setStringList(_kGroups, groups.toList());
    notifyListeners();
  }

  Future<void> addDomain(String domain) async {
    if (customDomains.contains(domain)) return;
    customDomains = [...customDomains, domain]..sort();
    await _prefs.setStringList(_kDomains, customDomains);
    notifyListeners();
  }

  Future<void> removeDomain(String domain) async {
    if (session != null) return;
    customDomains = [...customDomains]..remove(domain);
    await _prefs.setStringList(_kDomains, customDomains);
    notifyListeners();
  }

  Future<void> addApp(String exe, String label) async {
    customApps = {...customApps, exe.toLowerCase(): label};
    await _prefs.setString(_kApps, jsonEncode(customApps));
    notifyListeners();
  }

  Future<void> removeApp(String exe) async {
    if (session != null) return;
    customApps = {...customApps}..remove(exe);
    await _prefs.setString(_kApps, jsonEncode(customApps));
    notifyListeners();
  }

  // ---------------------------------------------------------------- sesión

  Future<void> start({required FocusMode mode, int minutes = 50, int cycles = 4, bool strict = false}) async {
    if (session != null) return;
    final now = DateTime.now();
    final phases = <FocusPhase>[];
    switch (mode) {
      case FocusMode.timer:
        phases.add(FocusPhase(work: true, start: now, end: now.add(Duration(minutes: minutes))));
      case FocusMode.open:
        phases.add(FocusPhase(work: true, start: now, end: null));
      case FocusMode.pomodoro:
        var t = now;
        for (var i = 0; i < cycles; i++) {
          phases.add(FocusPhase(work: true, start: t, end: t.add(pomodoroWork)));
          t = t.add(pomodoroWork);
          if (i < cycles - 1) {
            final b = (i % 4 == 3) ? pomodoroLongBreak : pomodoroBreak;
            phases.add(FocusPhase(work: false, start: t, end: t.add(b)));
            t = t.add(b);
          }
        }
    }
    final list = blockList;
    final rnd = Random.secure();
    session = FocusSession(
      id: List.generate(8, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join(),
      mode: mode,
      strict: strict && mode != FocusMode.open,
      phases: phases,
      domains: list.domains,
      allow: list.allow,
      apps: list.apps.keys.toList(),
      paths: list.paths,
      pathExceptions: list.pathExceptions,
      packages: list.packages,
      games: list.games,
      startedAt: now,
    );
    lastResult = null;
    lastMode = mode;
    lastMinutes = minutes;
    lastCycles = cycles;
    lastStrict = strict;
    await _prefs.setString(
      _kLast,
      jsonEncode({'mode': mode.name, 'minutes': minutes, 'cycles': cycles, 'strict': strict}),
    );
    _lastTick = now;
    _lastPhase = 0;
    await _changed();
    _startTimer();
  }

  /// Pausa por una emergencia. En sesiones estrictas, 30 min como máximo, y el
  /// tiempo de la pausa se suma al final (la pausa no acorta la sesión).
  Future<void> pause(Duration? length) async {
    final s = session;
    final p = phase;
    if (s == null || p == null || !p.work || s.pausedAt != null) return;
    if (s.strict) length = (length == null || length > maxStrictPause) ? maxStrictPause : length;
    final now = DateTime.now();
    _accumulate(now);
    s.pausedAt = now;
    s.pausedUntil = length == null ? null : now.add(length);
    s.remainingAtPause = p.end?.difference(now);
    s.plannedPause = length ?? Duration.zero;
    if (length != null) _shift(phaseIndex, length);
    await _changed();
  }

  Future<void> resume() async {
    final s = session;
    if (s == null || s.pausedAt == null) return;
    final now = DateTime.now();
    final idx = _phaseIndexAt(s.pausedAt!.add(const Duration(seconds: 1)));
    final diff = now.difference(s.pausedAt!) - s.plannedPause;
    // Sesión normal: se ajusta a la pausa real. Estricta: nunca se acorta.
    if (!s.strict || diff > Duration.zero) _shift(idx, diff);
    s.pausedAt = null;
    s.pausedUntil = null;
    s.plannedPause = Duration.zero;
    s.remainingAtPause = null;
    _lastTick = now;
    await _changed();
  }

  Future<void> skipBreak() async {
    final s = session;
    final p = phase;
    if (s == null || p == null || p.work || p.end == null) return;
    final now = DateTime.now();
    final saved = p.end!.difference(now);
    p.end = now;
    _shift(phaseIndex + 1, -saved);
    await _tick();
  }

  /// Termina la sesión antes de tiempo (no se puede si es estricta).
  Future<bool> stop() async {
    if (session == null || session!.strict) return false;
    await _finish(completed: false);
    return true;
  }

  /// Desplaza el fin de la fase [index] y las siguientes.
  void _shift(int index, Duration d) {
    final s = session!;
    for (var i = index; i < s.phases.length; i++) {
      final p = s.phases[i];
      if (i > index) p.start = p.start.add(d);
      p.end = p.end?.add(d);
    }
  }

  int _phaseIndexAt(DateTime t) {
    final s = session!;
    for (var i = 0; i < s.phases.length; i++) {
      final end = s.phases[i].end;
      if (end == null || end.isAfter(t)) return i;
    }
    return s.phases.length - 1;
  }

  void _accumulate(DateTime now) {
    final s = session;
    if (s == null) return;
    final dt = now.difference(_lastTick);
    _lastTick = now;
    // Si el PC se suspendió (el reloj saltó), ese tiempo no cuenta.
    if (s.pausedAt == null && (phase?.work ?? false) && dt > Duration.zero && dt < const Duration(seconds: 10)) {
      s.focusedSeconds += dt.inMilliseconds / 1000;
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  Future<void> _tick() async {
    final s = session;
    if (s == null || _disposed) return;
    final now = DateTime.now();
    _accumulate(now);
    if (s.pausedUntil != null && !now.isBefore(s.pausedUntil!)) {
      await resume();
      return;
    }
    final i = phaseIndex;
    if (i >= s.phases.length) {
      await _finish(completed: true);
      return;
    }
    if (i != _lastPhase) {
      _lastPhase = i;
      await _changed();
      return;
    }
    if (++_ticks % 30 == 0) {
      await _save();
      if (guardWriteFailed) await _syncGuard(); // p. ej. tras reparar Focus Guard
    }
    unawaited(_updateTooltip());
    notifyListeners();
  }

  Future<void> _finish({required bool completed}) async {
    final s = session;
    if (s == null) return;
    _accumulate(DateTime.now());
    final minutes = (s.focusedSeconds / 60).round();
    if (minutes > 0) {
      final k = dayKey(s.startedAt);
      history = {...history, k: (history[k] ?? 0) + minutes};
      // Solo se guardan los últimos 120 días.
      final keys = history.keys.toList()..sort();
      for (final old in keys.take(max(0, keys.length - 120))) {
        history.remove(old);
      }
      await _prefs.setString(_kHistory, jsonEncode(history));
    }
    lastResult = (minutes: minutes, completed: completed);
    // Se avisa antes de borrar la sesión: si no, al borrarla se cancelaba el
    // aviso programado (Windows) o el teléfono ya no tenía sesión que cerrar.
    if (completed) await _blocker.focusCompleted(alarm: alarmOnEnd);
    session = null;
    _timer?.cancel();
    _timer = null;
    _lastPhase = -1;
    await _changed();
  }

  Future<void> _changed() async {
    await _save();
    await _syncGuard();
    await _syncNotices();
    await _updateTooltip();
    if (!_disposed) notifyListeners();
  }

  Future<void> _save() async {
    final s = session;
    if (s == null) {
      await _prefs.remove(_kSession);
    } else {
      await _prefs.setString(_kSession, jsonEncode(s.toJson()));
    }
  }

  /// Lo que el guardián debe aplicar ahora (null = nada: sin sesión o en descanso).
  Map<String, dynamic>? guardPayload() {
    final s = session;
    final p = phase;
    if (s == null || p == null || !p.work) return null;
    return {
      'id': '${s.id}-$phaseIndex',
      'end': p.end?.toUtc().toIso8601String(),
      'strict': s.strict && p.end != null,
      'domains': s.domains,
      'allow': s.allow,
      'apps': s.apps,
      'paths': s.paths,
      'pathExceptions': s.pathExceptions,
      if (s.pausedAt != null)
        'pausedUntil': (s.pausedUntil ?? DateTime.now().add(const Duration(hours: 12))).toUtc().toIso8601String(),
    };
  }

  /// Android: la sesión entera, con todas sus ventanas de trabajo, para que los
  /// descansos y la vuelta al trabajo se apliquen aunque Focus esté cerrado.
  Map<String, dynamic>? nativePayload() {
    final s = session;
    if (s == null) return null;
    final now = DateTime.now();
    final windows = [
      for (final p in s.phases)
        if (p.work && (p.end == null || p.end!.isAfter(now)))
          {'s': p.start.millisecondsSinceEpoch, 'e': p.end?.millisecondsSinceEpoch ?? -1},
    ];
    if (windows.isEmpty) return null;
    return {
      'id': s.id,
      'strict': s.strict,
      'windows': windows,
      'domains': s.domains,
      'allow': s.allow,
      'packages': s.packages,
      'games': s.games,
      'alarm': alarmOnEnd,
      if (s.pausedAt != null)
        'pausedUntil': (s.pausedUntil ?? now.add(const Duration(hours: 12))).millisecondsSinceEpoch,
    };
  }

  Future<void> _syncGuard() async {
    final payload = _blocker.isSupported ? nativePayload() : guardPayload();
    final json = jsonEncode(payload);
    if (json == _lastGuardJson && !guardWriteFailed) return;
    final ok = await _blocker.setFocusSession(payload);
    _lastGuardJson = ok ? json : null;
    if (guardWriteFailed != !ok) {
      guardWriteFailed = !ok;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _syncNotices() async {
    final s = session;
    final list = <FocusNotice>[];
    if (s != null) {
      if (s.pausedAt != null) {
        if (s.pausedUntil != null) {
          list.add(FocusNotice(s.pausedUntil!, '⏯ Se acabó la pausa', 'Tu sesión de concentración continúa. ¡Vamos!'));
        }
      } else {
        final from = phaseIndex;
        final total = s.workBlocks;
        var block = workBlock;
        for (var i = from; i < s.phases.length; i++) {
          final p = s.phases[i];
          if (p.end == null) continue;
          final last = i == s.phases.length - 1;
          if (p.work && last) {
            // Respaldo por si Focus no está abierto: unos segundos después del fin.
            // Con Focus abierto, la sesión se cierra antes, este se cancela y el
            // aviso sale al momento (focusCompleted).
            list.add(FocusNotice(p.end!.add(const Duration(seconds: 5)), kFocusDoneTitle, kFocusDoneBody,
                alarm: alarmOnEnd));
          } else if (p.work) {
            final next = s.phases[i + 1];
            final mins = next.end!.difference(next.start).inMinutes;
            list.add(FocusNotice(p.end!, '☕ Hora del descanso', 'Descansa $mins min: estírate, toma agua, mira lejos.'));
          } else {
            block++;
            list.add(FocusNotice(p.end!, '🎯 De vuelta al trabajo', 'Empieza el bloque $block de $total.'));
          }
        }
      }
    }
    await _blocker.setFocusNotices(list);
  }

  Future<void> _updateTooltip() async {
    if (!DesktopShell.isDesktop) return;
    final s = session;
    String text = 'Focus';
    if (s != null) {
      final r = remaining;
      String mmss(Duration d) => 'quedan ${(d.inSeconds / 60).ceil()} min';
      if (paused) {
        text = 'Focus · Concentración en pausa';
      } else if (onBreak) {
        text = 'Focus · Descanso${r == null ? '' : ', ${mmss(r)}'}';
      } else {
        text = r == null ? 'Focus · Concentración' : 'Focus · Concentración, ${mmss(r)}';
      }
    }
    await DesktopShell.instance.setTooltip(text);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
