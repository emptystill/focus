import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/milestones.dart';
import '../data/quotes.dart';
import '../services/blocker_service.dart';
import '../services/guard_alerts.dart';
import '../services/sync_service.dart';
import '../services/updater.dart';
import 'body.dart';
import 'focus_controller.dart';
import 'insights.dart';
import 'sleep.dart';
import 'steps.dart';
import 'weekly.dart';

/// Hitos de la racha, en días.
const List<int> kMilestones = [1, 3, 7, 14, 21, 30, 60, 90, 180, 365];

class Relapse {
  Relapse({required this.date, required this.streakDays, this.note, this.triggers = const []});

  final DateTime date;
  final int streakDays;
  final String? note;
  final List<String> triggers;

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'streakDays': streakDays,
        'note': note,
        'triggers': triggers,
      };

  factory Relapse.fromJson(Map<String, dynamic> j) => Relapse(
        date: DateTime.parse(j['date'] as String),
        streakDays: (j['streakDays'] as num).toInt(),
        note: j['note'] as String?,
        triggers: (j['triggers'] as List<dynamic>? ?? []).cast<String>(),
      );
}

/// App bloqueada por el escudo avanzado.
class BlockedApp {
  BlockedApp({required this.package, required this.label, required this.nightOnly});

  final String package;
  final String label;

  /// true: sólo en horario nocturno; false: siempre.
  final bool nightOnly;

  Map<String, dynamic> toJson() => {'label': label, 'nightOnly': nightOnly};

  factory BlockedApp.fromJson(String package, Map<String, dynamic> j) => BlockedApp(
        package: package,
        label: j['label'] as String? ?? package,
        nightOnly: j['nightOnly'] as bool? ?? false,
      );
}

/// Resumen de una copia de seguridad antes de restaurarla.
class BackupInfo {
  const BackupInfo({this.created, this.streakStart, required this.hasRutina});

  final DateTime? created;
  final DateTime? streakStart;
  final bool hasRutina;
}

/// Estado global de la app: racha, recaídas, tentaciones superadas,
/// protección y la espera obligatoria para desactivarla.
class AppState extends ChangeNotifier {
  AppState._(this._prefs, this.blocker) : focus = FocusController(_prefs, blocker) {
    steps = StepsController(_prefs, blocker);
    sleep = SleepController(_prefs, blocker, onSchedule: (bed, wake) => unawaited(setNightSchedule(bed, wake)));
    sync = SyncService(
      PrefsSyncStore(_prefs),
      export: exportBackup,
      apply: (json) => restoreBackup(json, keepMissing: true),
      storeDir: _syncDir(),
    );
  }

  /// Sincronización por Wi‑Fi con el PC y los otros teléfonos.
  late final SyncService sync;

  static Directory? _syncDir() {
    if (kIsWeb) return null;
    if (Platform.isWindows) {
      final base = Platform.environment['APPDATA'];
      return base == null ? null : Directory('$base${Platform.pathSeparator}Focus');
    }
    return null;
  }

  /// Pasos del día con el contador del teléfono (Android).
  late final StepsController steps;

  /// Sueño: modo noche y despertador con QR (Android).
  late final SleepController sleep;

  /// Modo concentración (solo Windows).
  final FocusController focus;

  /// Tiempo que hay que esperar para poder desactivar la protección.
  static const Duration disableDelay = Duration(minutes: 45);

  /// Una vez cumplida la espera, hay este margen para confirmar; si no, se cancela.
  static const Duration confirmWindow = Duration(minutes: 10);

  static const _kStreakStart = 'streak_start';
  static const _kBest = 'best_streak_days';
  static const _kUrges = 'urges_defeated';
  static const _kReason = 'reason'; // versión antigua: una sola razón
  static const _kReasons = 'reasons';
  static const _kLetter = 'letter';
  static const _kCustom = 'custom_domains';
  static const _kDisableReq = 'disable_requested_at';
  static const _kRelapses = 'relapses';
  /// Versiones anteriores guardaban un contacto de confianza: se borra al abrir.
  static const _kOldContact = ['contact_name', 'contact_phone'];
  static const _kAppLock = 'app_lock';
  static const _kKeywords = 'guard_keywords';
  static const _kBlockedApps = 'guard_apps';
  static const _kNightStart = 'night_start';
  static const _kNightEnd = 'night_end';
  static const _kUrgeEvents = 'urge_events';
  static const _kCheckIns = 'check_ins';
  static const _kReminders = 'reminders';
  static const _kBody = 'body_summary';
  static const _kUpdateAuto = 'update_auto';
  static const _kUpdateChecked = 'update_last_check';

  static Future<AppState> create() async {
    final prefs = await SharedPreferences.getInstance();
    final state = AppState._(prefs, BlockerService());
    state._load();
    state._startTicker();
    unawaited(state.blocker.setCustomDomains(state.customDomains));
    unawaited(state.refreshStatus());
    unawaited(state.blocker.updateWidget(state.streakStart));
    unawaited(state._syncGuard());
    unawaited(state.refreshInsights());
    unawaited(state.sleep.start());
    unawaited(state.steps.refresh());
    unawaited(state._autoCheckUpdates());
    unawaited(state.sync.start());
    unawaited(state.blocker.setUpdateCheck(state.autoUpdateCheck));
    // En Windows Focus vive días en la bandeja: se vuelve a mirar cada tanto.
    state._updateTimer = Timer.periodic(const Duration(hours: 1), (_) => state._autoCheckUpdates());
    return state;
  }

  final SharedPreferences _prefs;
  final BlockerService blocker;

  late DateTime streakStart;
  int _bestStreakDays = 0;
  List<Relapse> relapses = [];
  int urgesDefeated = 0;

  /// "Mis razones": por qué haces esto (se muestran en el inicio y en el SOS).
  List<String> reasons = [];

  /// Carta a ti mismo para leer en el momento de la tentación.
  String letter = '';
  List<String> customDomains = [];
  DateTime? disableRequestedAt;
  BlockerStatus status = BlockerStatus.unknown;
  DateTime now = DateTime.now();
  bool appLockEnabled = false;

  /// Palabras extra que el escudo avanzado bloquea.
  List<String> customKeywords = [];

  /// Apps bloqueadas: paquete -> BlockedApp.
  Map<String, BlockedApp> blockedApps = {};

  /// Resumen de Mi Rutina (pestaña Cuerpo).
  BodySummary? body;

  /// Cada incremento pide a la pestaña Cuerpo abrir la sesión rápida.
  final ValueNotifier<int> trainNowRequests = ValueNotifier(0);

  List<UrgeEvent> urgeEvents = [];
  Map<String, CheckIn> checkIns = {};
  List<DateTime> blockLog = [];

  /// Recordatorios: minutos desde medianoche.
  bool morningReminder = true;
  int morningAt = 9 * 60;
  bool eveningReminder = true;
  int eveningAt = 21 * 60 + 30;
  bool riskAlerts = true;

  /// Mensajes de ánimo con las horas de racha, [motivationPerDay] veces al día.
  bool motivationOn = true;
  int motivationPerDay = 2;

  /// Aviso al cumplir cada logro de la racha (12 h, 1 día, 1 semana…).
  bool milestonesOn = true;

  /// Resumen semanal: aviso los domingos a las 19:00.
  bool weeklyOn = true;

  // ---------------- Actualizaciones ----------------

  /// Versión nueva disponible en GitHub (null = al día o sin comprobar).
  UpdateInfo? update;
  bool get autoUpdateCheck => _prefs.getBool(_kUpdateAuto) ?? true;
  Timer? _updateTimer;
  /// Cada cuánto se consulta GitHub (la API pública permite 60 consultas por hora).
  static const _updateEvery = Duration(hours: 2);

  Future<void> setAutoUpdateCheck(bool value) async {
    await _prefs.setBool(_kUpdateAuto, value);
    notifyListeners();
    unawaited(blocker.setUpdateCheck(value));
    if (value) unawaited(_autoCheckUpdates());
  }

  Future<void> _autoCheckUpdates() async {
    if (!autoUpdateCheck || _disposed) return;
    final last = DateTime.tryParse(_prefs.getString(_kUpdateChecked) ?? '');
    if (last != null && DateTime.now().difference(last) < _updateEvery) return;
    try {
      final info = await checkForUpdates();
      if (info != null) await _notifyUpdate(info);
    } catch (_) {
      // Sin conexión: se intentará más tarde.
    }
  }

  static const _kUpdateNotified = 'update_notified';

  /// Windows: aviso de versión nueva, una sola vez por versión. (En Android lo
  /// hace una alarma del sistema aunque la app esté cerrada: UpdateCheck.kt.)
  Future<void> _notifyUpdate(UpdateInfo info) async {
    if (!blocker.isWindows || _prefs.getString(_kUpdateNotified) == info.version) return;
    await _prefs.setString(_kUpdateNotified, info.version);
    await blocker.showAlert(
      9810,
      '⬆️ Nueva versión de Focus',
      'La versión ${info.version} ya está disponible. Toca para actualizar.',
      action: 'update',
    );
  }

  /// Consulta GitHub. Lanza excepción si no hay conexión.
  Future<UpdateInfo?> checkForUpdates() async {
    final info = await Updater.check();
    await _prefs.setString(_kUpdateChecked, DateTime.now().toIso8601String());
    update = info;
    if (!_disposed) notifyListeners();
    return info;
  }

  /// Horario nocturno en minutos desde medianoche.
  int nightStart = 23 * 60;
  int nightEnd = 6 * 60;

  Timer? _ticker;
  int _ticks = 0;

  /// Reloj de cada segundo. Sólo lo escuchan las partes que muestran contadores,
  /// para no redibujar toda la app cada segundo.
  final ValueNotifier<DateTime> clock = ValueNotifier(DateTime.now());

  void _load() {
    // Valores por defecto (importa al recargar tras restaurar una copia).
    body = null;
    checkIns = {};
    blockedApps = {};
    relapses = [];
    morningReminder = true;
    morningAt = 9 * 60;
    eveningReminder = true;
    eveningAt = 21 * 60 + 30;
    riskAlerts = true;
    motivationOn = true;
    motivationPerDay = 2;
    milestonesOn = true;
    weeklyOn = true;
    final start = _prefs.getString(_kStreakStart);
    if (start == null) {
      streakStart = DateTime.now();
      _prefs.setString(_kStreakStart, streakStart.toIso8601String());
    } else {
      streakStart = DateTime.tryParse(start) ?? DateTime.now();
    }
    _bestStreakDays = _prefs.getInt(_kBest) ?? 0;
    urgesDefeated = _prefs.getInt(_kUrges) ?? 0;
    reasons = _prefs.getStringList(_kReasons) ?? [];
    final oldReason = _prefs.getString(_kReason) ?? '';
    if (oldReason.isNotEmpty && !reasons.contains(oldReason)) {
      reasons.insert(0, oldReason);
      _prefs.setStringList(_kReasons, reasons);
    }
    _prefs.remove(_kReason);
    letter = _prefs.getString(_kLetter) ?? '';
    customDomains = _prefs.getStringList(_kCustom) ?? [];
    for (final k in _kOldContact) {
      _prefs.remove(k);
    }
    appLockEnabled = _prefs.getBool(_kAppLock) ?? false;
    customKeywords = _prefs.getStringList(_kKeywords) ?? [];
    nightStart = _prefs.getInt(_kNightStart) ?? 23 * 60;
    nightEnd = _prefs.getInt(_kNightEnd) ?? 6 * 60;
    final bodyRaw = _prefs.getString(_kBody);
    if (bodyRaw != null) {
      try {
        body = BodySummary.fromJson(jsonDecode(bodyRaw) as Map<String, dynamic>);
      } catch (_) {}
    }
    urgeEvents = _decodeList(_kUrgeEvents, UrgeEvent.fromJson);
    final ciRaw = _prefs.getString(_kCheckIns);
    if (ciRaw != null) {
      try {
        final m = jsonDecode(ciRaw) as Map<String, dynamic>;
        checkIns = m.map((k, v) => MapEntry(k, CheckIn.fromJson(v as Map<String, dynamic>)));
      } catch (_) {
        checkIns = {};
      }
    }
    final remRaw = _prefs.getString(_kReminders);
    if (remRaw != null) {
      try {
        final r = jsonDecode(remRaw) as Map<String, dynamic>;
        morningReminder = r['morningOn'] as bool? ?? true;
        morningAt = (r['morningAt'] as num?)?.toInt() ?? 9 * 60;
        eveningReminder = r['eveningOn'] as bool? ?? true;
        eveningAt = (r['eveningAt'] as num?)?.toInt() ?? 21 * 60 + 30;
        riskAlerts = r['riskOn'] as bool? ?? true;
        motivationOn = r['motivationOn'] as bool? ?? true;
        motivationPerDay = ((r['motivationPerDay'] as num?)?.toInt() ?? 2).clamp(1, 3);
        milestonesOn = r['milestonesOn'] as bool? ?? true;
        weeklyOn = r['weeklyOn'] as bool? ?? true;
      } catch (_) {}
    }
    final appsRaw = _prefs.getString(_kBlockedApps);
    if (appsRaw != null) {
      try {
        final m = jsonDecode(appsRaw) as Map<String, dynamic>;
        blockedApps = m.map((k, v) => MapEntry(k, BlockedApp.fromJson(k, v as Map<String, dynamic>)));
      } catch (_) {
        blockedApps = {};
      }
    }
    final req = _prefs.getString(_kDisableReq);
    disableRequestedAt = req == null ? null : DateTime.tryParse(req);

    final raw = _prefs.getString(_kRelapses);
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        relapses = list.map((e) => Relapse.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        relapses = [];
      }
    }
  }

  List<T> _decodeList<T>(String key, T Function(Map<String, dynamic>) fromJson) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>).map((e) => fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  void _startTicker() {
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final previous = now;
      now = DateTime.now();
      _ticks++;
      _expireDisableRequestIfNeeded();
      sleep.expireIfNeeded(now);
      if (_ticks % 30 == 0) unawaited(sleep.refresh());
      if (_ticks % 60 == 0) unawaited(steps.refresh());
      if (_ticks % 5 == 0) unawaited(refreshStatus());
      clock.value = now;
      // Al cambiar de día (o de franja mañana/noche) sí se actualiza todo.
      if (previous.day != now.day || (previous.hour < 17) != (now.hour < 17)) notifyListeners();
    });
  }

  bool _disposed = false;

  /// Las tareas en segundo plano (p. ej. leer el estado) pueden terminar después de cerrar.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _updateTimer?.cancel();
    focus.dispose();
    sync.dispose();
    sleep.dispose();
    steps.dispose();
    clock.dispose();
    trainNowRequests.dispose();
    super.dispose();
  }

  // ---------------- Racha ----------------

  Duration get streak {
    final d = now.difference(streakStart);
    return d.isNegative ? Duration.zero : d;
  }

  int get streakDays => streak.inDays;

  int get bestStreakDays => math.max(_bestStreakDays, streakDays);

  int? get nextMilestone {
    for (final m in kMilestones) {
      if (m > streakDays) return m;
    }
    return null;
  }

  int get previousMilestone {
    var prev = 0;
    for (final m in kMilestones) {
      if (m <= streakDays) prev = m;
    }
    return prev;
  }

  /// Progreso (0..1) entre el hito anterior y el siguiente.
  double get progressToNextMilestone {
    final next = nextMilestone;
    if (next == null) return 1;
    final prev = previousMilestone;
    final exactDays = streak.inMinutes / Duration.minutesPerDay;
    return ((exactDays - prev) / (next - prev)).clamp(0.0, 1.0).toDouble();
  }

  Future<void> registerRelapse({String? note, List<String> triggers = const []}) async {
    _bestStreakDays = bestStreakDays;
    relapses.insert(
      0,
      Relapse(
        date: DateTime.now(),
        streakDays: streakDays,
        note: (note == null || note.trim().isEmpty) ? null : note.trim(),
        triggers: triggers,
      ),
    );
    streakStart = DateTime.now();
    now = streakStart;
    await _prefs.setInt(_kBest, _bestStreakDays);
    await _prefs.setString(_kStreakStart, streakStart.toIso8601String());
    await _prefs.setString(_kRelapses, jsonEncode(relapses.map((r) => r.toJson()).toList()));
    await blocker.updateWidget(streakStart);
    notifyListeners();
    unawaited(_syncReminders());
  }

  // ---------------- Bloqueo de la app ----------------

  Future<void> setAppLock(bool enabled) async {
    appLockEnabled = enabled;
    await _prefs.setBool(_kAppLock, enabled);
    notifyListeners();
  }

  Future<void> registerUrgeDefeated({List<String> triggers = const []}) async {
    urgesDefeated++;
    urgeEvents.add(UrgeEvent(date: DateTime.now(), triggers: triggers));
    if (urgeEvents.length > 500) urgeEvents = urgeEvents.sublist(urgeEvents.length - 500);
    await _prefs.setInt(_kUrges, urgesDefeated);
    await _prefs.setString(_kUrgeEvents, jsonEncode(urgeEvents.map((e) => e.toJson()).toList()));
    notifyListeners();
    unawaited(_syncReminders());
  }

  /// Una de tus razones, distinta cada día.
  String get reasonOfTheDay {
    if (reasons.isEmpty) return '';
    final day = DateTime(now.year, now.month, now.day).difference(DateTime(2024)).inDays;
    return reasons[day % reasons.length];
  }

  Future<void> setReasons(List<String> values) async {
    reasons = [for (final r in values) if (r.trim().isNotEmpty) r.trim()];
    await _prefs.setStringList(_kReasons, reasons);
    notifyListeners();
    unawaited(_syncReminders());
  }

  Future<void> setLetter(String value) async {
    letter = value.trim();
    await _prefs.setString(_kLetter, letter);
    notifyListeners();
  }

  // ---------------- Protección ----------------

  Future<bool> enableProtection() async {
    final ok = await blocker.start();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await refreshStatus();
    return ok;
  }

  Future<void> refreshStatus() async {
    final s = await blocker.status();
    final changed = s.state != status.state ||
        s.blockedCount != status.blockedCount ||
        s.enabled != status.enabled ||
        s.revokedAt != status.revokedAt ||
        s.guardEnabled != status.guardEnabled ||
        s.disabling != status.disabling ||
        s.guardOutdated != status.guardOutdated ||
        s.issues.length != status.issues.length ||
        s.tamper.length != status.tamper.length ||
        s.batteryOk != status.batteryOk ||
        s.vpnRestarts != status.vpnRestarts;
    status = s;
    if (changed) notifyListeners();
    if (blocker.isWindows) await _checkGuardAlerts(s);
  }

  // ---------------- Ahorro de batería (Android) ----------------

  static const _kBatteryCard = 'battery_card_dismissed';

  /// Tarjeta "Que el teléfono no apague Focus": vuelve si el teléfono cierra la
  /// protección otra vez después de ocultarla.
  bool get showBatteryCard {
    final s = status;
    if (!s.enabled) return false;
    if (!s.batteryOk) return true;
    final dismissedAt = _prefs.getInt(_kBatteryCard) ?? -1;
    return (s.aggressiveMaker || s.vpnRestarts > 0) && s.vpnRestarts > dismissedAt;
  }

  Future<void> dismissBatteryCard() async {
    await _prefs.setInt(_kBatteryCard, status.vpnRestarts);
    notifyListeners();
  }

  // ---------------- Resumen semanal ----------------

  WeeklySummary get weekly => WeeklySummary.compute(
        now: DateTime.now(),
        streakStart: streakStart,
        relapses: [for (final r in relapses) (date: r.date, triggers: r.triggers)],
        urges: urgeEvents,
        checkIns: checkIns,
        blocks: blockLog,
        focusHistory: focus.history,
        workoutDates: body?.workoutDates ?? const [],
      );

  // ---------------- Avisos de manipulación (Windows) ----------------

  static const _kTamperSeen = 'guard_tamper_seen';
  static const _kStaleNotified = 'guard_stale_notified';
  DateTime? _guardStaleSince;
  bool _checkingAlerts = false;

  /// Lo reparado en los últimos 7 días (se muestra en Protección).
  List<GuardTamper> get recentTamper {
    final from = DateTime.now().toUtc().subtract(const Duration(days: 7));
    return [for (final t in status.tamper.reversed) if (t.at.isAfter(from)) t];
  }

  Future<void> _checkGuardAlerts(BlockerStatus s) async {
    if (_checkingAlerts) return;
    _checkingAlerts = true;
    try {
      final seenText = _prefs.getString(_kTamperSeen);
      final staleNotified = _prefs.getBool(_kStaleNotified) ?? false;
      final r = checkGuardAlerts(
        now: DateTime.now(),
        installed: s.guardInstalled,
        protectionOn: s.enabled,
        lastRun: s.guardLastRun,
        tamper: s.tamper,
        seenUntil: DateTime.tryParse(seenText ?? ''),
        staleNotified: staleNotified,
        staleSince: _guardStaleSince,
      );
      _guardStaleSince = r.staleSince;
      // Solo se escribe si cambia (esto se revisa cada 5 s).
      final newSeen = r.seenUntil?.toIso8601String();
      if (newSeen != null && newSeen != seenText) await _prefs.setString(_kTamperSeen, newSeen);
      if (r.staleNotified != staleNotified) await _prefs.setBool(_kStaleNotified, r.staleNotified);
      for (var i = 0; i < r.alerts.length; i++) {
        await blocker.showAlert(9800 + i, r.alerts[i].title, r.alerts[i].body);
      }
    } finally {
      _checkingAlerts = false;
    }
  }

  // ---------------- Espera obligatoria ----------------

  bool get disablePending => disableRequestedAt != null;

  Duration get disableRemaining {
    final req = disableRequestedAt;
    if (req == null) return Duration.zero;
    final r = req.add(disableDelay).difference(now);
    return r.isNegative ? Duration.zero : r;
  }

  bool get canConfirmDisable => disablePending && disableRemaining == Duration.zero;

  Duration get confirmWindowRemaining {
    final req = disableRequestedAt;
    if (req == null) return Duration.zero;
    final r = req.add(disableDelay + confirmWindow).difference(now);
    return r.isNegative ? Duration.zero : r;
  }

  double get disableProgress {
    if (!disablePending) return 0;
    final done = disableDelay - disableRemaining;
    return (done.inSeconds / disableDelay.inSeconds).clamp(0.0, 1.0).toDouble();
  }

  Future<void> requestDisable() async {
    disableRequestedAt = DateTime.now();
    await _prefs.setString(_kDisableReq, disableRequestedAt!.toIso8601String());
    await _syncGuard();
    notifyListeners();
  }

  /// El usuario se arrepiente de desactivar: cuenta como tentación superada.
  Future<void> cancelDisable() async {
    disableRequestedAt = null;
    await _prefs.remove(_kDisableReq);
    await _syncGuard();
    await registerUrgeDefeated();
  }

  Future<void> confirmDisable() async {
    if (!canConfirmDisable) return;
    // Primero se apaga (en Windows: se confirma al guardián, que aún necesita la petición).
    await blocker.stop();
    disableRequestedAt = null;
    await _prefs.remove(_kDisableReq);
    await _syncGuard();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await refreshStatus();
  }

  void _expireDisableRequestIfNeeded() {
    final req = disableRequestedAt;
    if (req != null && now.isAfter(req.add(disableDelay + confirmWindow))) {
      // Pasó la ventana sin confirmar: la tentación se fue sola.
      disableRequestedAt = null;
      _prefs.remove(_kDisableReq);
      unawaited(_syncGuard());
      unawaited(registerUrgeDefeated());
    }
  }

  // ---------------- Revisión diaria y patrones ----------------

  CheckIn get today => checkIns[dayKey(now)] ?? CheckIn();

  Future<void> commitToday(String plan) async {
    final c = today
      ..committedAt = DateTime.now()
      ..plan = plan.trim();
    checkIns[dayKey(now)] = c;
    await _saveCheckIns();
  }

  Future<void> reviewToday({required int mood, required int energy, required int urges, String note = ''}) async {
    final c = today
      ..reviewedAt = DateTime.now()
      ..mood = mood
      ..energy = energy
      ..urges = urges
      ..note = note.trim();
    checkIns[dayKey(now)] = c;
    await _saveCheckIns();
  }

  Future<void> _saveCheckIns() async {
    // Se guardan los últimos 120 días.
    if (checkIns.length > 120) {
      final keys = checkIns.keys.toList()..sort();
      for (final k in keys.take(checkIns.length - 120)) {
        checkIns.remove(k);
      }
    }
    await _prefs.setString(_kCheckIns, jsonEncode(checkIns.map((k, v) => MapEntry(k, v.toJson()))));
    notifyListeners();
  }

  /// Revisiones de los últimos [days] días que tienen repaso nocturno.
  List<CheckIn> recentReviews(int days) => [
        for (var i = 0; i < days; i++)
          if (checkIns[dayKey(now.subtract(Duration(days: i)))]?.reviewed ?? false)
            checkIns[dayKey(now.subtract(Duration(days: i)))]!,
      ];

  Insights? _insights;
  String? _insightsKey;

  /// Se recalcula sólo cuando cambian los datos (o el día).
  Insights get insights {
    final key = '${urgeEvents.length}|${relapses.length}|${blockLog.length}|'
        '${body?.workoutDates.length}|${dayKey(now)}';
    if (key != _insightsKey || _insights == null) {
      _insightsKey = key;
      _insights = Insights(
        urges: urgeEvents,
        relapseDates: relapses.map((r) => r.date).toList(),
        relapseTriggers: relapses.map((r) => r.triggers).toList(),
        blocks: blockLog,
        workoutDates: body?.workoutDates ?? const [],
        today: now,
      );
    }
    return _insights!;
  }

  // ---------------- Cuerpo (Mi Rutina) ----------------

  /// Mi Rutina guardó sus datos: actualizamos el resumen.
  void updateBodyFromRutina(String raw) {
    final summary = BodySummary.fromRutinaState(raw);
    if (summary == null) return;
    body = summary;
    _prefs.setString(_kBody, jsonEncode(summary.toJson()));
    notifyListeners();
  }

  /// Desde el SOS: cambiar las ganas por una sesión rápida de entrenamiento.
  void requestTrainNow() => trainNowRequests.value++;

  /// El SOS se cerró eligiendo entrenar.
  bool trainNowPending = false;

  /// La pestaña Cuerpo registra aquí cómo leer y escribir los datos de Mi Rutina
  /// (para incluirlos en la copia de seguridad de Focus).
  Future<String?> Function()? exportRutina;
  Future<bool> Function(String data)? importRutina;

  /// Mi Rutina recibida (copia o sincronización) antes de que cargara la pestaña Cuerpo.
  String? pendingRutina;

  // ---------------- Copia de seguridad ----------------

  static const _kLastBackup = 'last_backup';
  static const _backupApp = 'focus';
  static const _backupVersion = 1;

  /// Claves que una copia nunca restaura: la espera para desactivar sigue su curso.
  static const _notRestored = {
    _kDisableReq,
    _kLastBackup,
    _kUpdateChecked,
    'focus_session',
    _kTamperSeen,
    _kStaleNotified,
    _kUpdateNotified,
  };

  /// Claves de este dispositivo que ni se copian ni se restauran.
  static bool _local(String k) => _notRestored.contains(k) || SyncService.isLocalKey(k);

  /// Se guardan en la copia pero se restauran aparte, con sus propias reglas.
  static const _restoredApart = SleepController.backupKeys;

  DateTime? get lastBackup {
    final v = _prefs.getString(_kLastBackup);
    return v == null ? null : DateTime.tryParse(v);
  }

  /// Todo Focus (y Mi Rutina con sus fotos, si está disponible) en un JSON.
  Future<String> exportBackup() async {
    final prefs = <String, Object>{};
    for (final k in _prefs.getKeys()) {
      if (_local(k)) continue;
      final v = _prefs.get(k);
      if (v is String) prefs[k] = {'s': v};
      if (v is int) prefs[k] = {'i': v};
      if (v is double) prefs[k] = {'d': v};
      if (v is bool) prefs[k] = {'b': v};
      if (v is List) prefs[k] = {'l': v.cast<String>()};
    }
    String? rutina;
    try {
      rutina = await exportRutina?.call();
    } catch (_) {}
    // Pasos y mañanas viven en la parte nativa (Android).
    if (steps.supported) await steps.refresh();
    if (sleep.supported) await sleep.refresh();
    return jsonEncode({
      'app': _backupApp,
      'version': _backupVersion,
      'created': DateTime.now().toIso8601String(),
      'prefs': prefs,
      'rutina': rutina,
      if (steps.supported) 'native': {'steps': steps.daysJson, 'sleepLog': sleep.logJson},
    });
  }

  Future<void> markBackupSaved() async {
    await _prefs.setString(_kLastBackup, DateTime.now().toIso8601String());
    notifyListeners();
  }

  /// Lee la fecha y el resumen de una copia sin restaurarla (para confirmar).
  static BackupInfo? inspectBackup(String json) {
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      if (data['app'] != _backupApp || data['prefs'] is! Map) return null;
      final prefs = data['prefs'] as Map<String, dynamic>;
      final start = (prefs[_kStreakStart] as Map?)?['s'] as String?;
      return BackupInfo(
        created: DateTime.tryParse(data['created'] as String? ?? ''),
        streakStart: start == null ? null : DateTime.tryParse(start),
        hasRutina: data['rutina'] is String,
      );
    } catch (_) {
      return null;
    }
  }

  /// Restaura una copia. Nunca baja la protección: las palabras clave, los dominios
  /// y las apps bloqueadas se suman a los actuales, no se reemplazan.
  /// Con [keepMissing] (sincronización) se conservan los ajustes que la copia no trae,
  /// como los propios del PC. Devuelve false si la copia no es válida.
  Future<bool> restoreBackup(String json, {bool keepMissing = false}) async {
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      return false;
    }
    if (data['app'] != _backupApp || data['prefs'] is! Map) return false;
    final incoming = data['prefs'] as Map<String, dynamic>;

    final keepKeywords = {...customKeywords};
    final keepDomains = {...customDomains};
    final keepApps = Map.of(blockedApps);

    if (!keepMissing) {
      for (final k in _prefs.getKeys().toList()) {
        if (!_local(k) && !_restoredApart.contains(k)) await _prefs.remove(k);
      }
    }
    for (final e in incoming.entries) {
      if (_local(e.key) || _restoredApart.contains(e.key) || e.value is! Map) continue;
      final v = e.value as Map<String, dynamic>;
      if (v.containsKey('s')) await _prefs.setString(e.key, v['s'] as String);
      if (v.containsKey('i')) await _prefs.setInt(e.key, (v['i'] as num).toInt());
      if (v.containsKey('d')) await _prefs.setDouble(e.key, (v['d'] as num).toDouble());
      if (v.containsKey('b')) await _prefs.setBool(e.key, v['b'] as bool);
      if (v.containsKey('l')) await _prefs.setStringList(e.key, (v['l'] as List).cast<String>());
    }

    _load();
    customKeywords = {...keepKeywords, ...customKeywords}.toList();
    customDomains = {...keepDomains, ...customDomains}.toList();
    blockedApps = {...blockedApps, ...keepApps};
    await _prefs.setStringList(_kCustom, customDomains);
    await _saveGuard();

    // Sueño: nunca baja el horario sin la espera de 45 min.
    await sleep.restore((incoming['sleep_settings'] as Map?)?['s'] as String?);
    steps.reload();
    final native = data['native'];
    if (native is Map) {
      await blocker.importNativeBackup(steps: native['steps'] as String?, sleepLog: native['sleepLog'] as String?);
      await steps.refresh();
      await sleep.refresh();
    }

    final rutina = data['rutina'];
    // Al sincronizar, Mi Rutina solo se importa si cambió (importarla recarga la pestaña Cuerpo).
    final rutinaHash = rutina is String ? SyncService.hashOf(rutina) : null;
    if (rutina is String && !(keepMissing && rutinaHash == _prefs.getString(SyncService.kRutinaHash))) {
      if (keepMissing) await _prefs.setString(SyncService.kRutinaHash, rutinaHash!);
      // Si la pestaña Cuerpo aún no cargó, se aplica en cuanto cargue.
      final import = importRutina;
      var done = false;
      if (import != null) {
        try {
          done = await import(rutina);
        } catch (_) {}
      }
      if (!done) pendingRutina = rutina;
    }

    await blocker.setCustomDomains(customDomains);
    await blocker.updateWidget(streakStart);
    await _syncGuard();
    await _syncReminders();
    _insights = null;
    notifyListeners();
    return true;
  }

  /// Lee el registro de bloqueos del sistema y reprograma los recordatorios.
  Future<void> refreshInsights() async {
    blockLog = await blocker.getBlockLog();
    notifyListeners();
    await _syncReminders();
  }

  Future<void> setReminders({
    bool? morningOn,
    int? morning,
    bool? eveningOn,
    int? evening,
    bool? riskOn,
    bool? motivation,
    int? perDay,
    bool? milestones,
    bool? weekly,
  }) async {
    morningReminder = morningOn ?? morningReminder;
    morningAt = morning ?? morningAt;
    eveningReminder = eveningOn ?? eveningReminder;
    eveningAt = evening ?? eveningAt;
    riskAlerts = riskOn ?? riskAlerts;
    motivationOn = motivation ?? motivationOn;
    motivationPerDay = (perDay ?? motivationPerDay).clamp(1, 3);
    milestonesOn = milestones ?? milestonesOn;
    weeklyOn = weekly ?? weeklyOn;
    await _prefs.setString(
      _kReminders,
      jsonEncode({
        'morningOn': morningReminder,
        'morningAt': morningAt,
        'eveningOn': eveningReminder,
        'eveningAt': eveningAt,
        'riskOn': riskAlerts,
        'motivationOn': motivationOn,
        'motivationPerDay': motivationPerDay,
        'milestonesOn': milestonesOn,
        'weeklyOn': weeklyOn,
      }),
    );
    notifyListeners();
    await _syncReminders();
  }

  Future<void> _syncReminders() {
    final list = <Map<String, dynamic>>[
      if (morningReminder)
        {
          'id': 1,
          'weekday': 0,
          'hour': morningAt ~/ 60,
          'minute': morningAt % 60,
          'title': '☀️ Tu compromiso de hoy',
          'text': 'Empieza el día eligiendo tu libertad. Toca para comprometerte.',
          'action': 'checkin_morning',
        },
      if (eveningReminder)
        {
          'id': 2,
          'weekday': 0,
          'hour': eveningAt ~/ 60,
          'minute': eveningAt % 60,
          'title': '🌙 ¿Cómo te fue hoy?',
          'text': 'Tómate 30 segundos para tu revisión del día.',
          'action': 'checkin_evening',
        },
    ];
    if (riskAlerts) {
      final slots = insights.riskSlots();
      for (var i = 0; i < slots.length; i++) {
        final slot = slots[i];
        // Aviso 30 min antes de que empiece la franja.
        var weekday = slot.weekday + 1; // ISO: 1 = lunes
        var minutes = slot.block * 4 * 60 - 30;
        if (minutes < 0) {
          minutes += 24 * 60;
          weekday = weekday == 1 ? 7 : weekday - 1;
        }
        list.add({
          'id': 10 + i,
          'weekday': weekday,
          'hour': minutes ~/ 60,
          'minute': minutes % 60,
          'title': '⚠️ Se acerca una hora difícil',
          'text': '${slot.label} suelen ser complicados para ti. Ten un plan: sal, '
              'muévete o abre el SOS.',
          'action': 'sos',
        });
      }
    }
    if (weeklyOn) {
      list.add({
        'id': 20,
        'weekday': 7,
        'hour': 19,
        'minute': 0,
        'title': '📊 Tu semana en Focus',
        'text': 'Mira cómo te fue estos 7 días y qué puedes mejorar la próxima semana.',
        'action': 'weekly',
      });
    }
    if (motivationOn) {
      final quotes = [
        ...kQuotes,
        for (final r in reasons) 'Recuerda por qué empezaste: “$r”.',
      ];
      final times = _motivationTimes[motivationPerDay] ?? _motivationTimes[2]!;
      for (var i = 0; i < times.length; i++) {
        list.add({
          'id': 30 + i,
          'kind': 'motivation',
          'weekday': 0,
          'hour': times[i] ~/ 60,
          'minute': times[i] % 60,
          'streakStart': streakStart.millisecondsSinceEpoch,
          'quotes': quotes,
          'action': '',
        });
      }
    }
    if (milestonesOn) {
      list.add({
        'id': 90,
        'kind': 'milestones',
        'weekday': 0,
        'hour': 0,
        'minute': 0,
        'streakStart': streakStart.millisecondsSinceEpoch,
        'items': [for (final m in kStreakNotices) m.toJson()],
        'action': '',
      });
    }
    return blocker.setReminders(jsonEncode(list));
  }

  /// Horas de los mensajes de ánimo (minutos desde medianoche) según cuántos al día.
  static const Map<int, List<int>> _motivationTimes = {
    1: [13 * 60],
    2: [10 * 60 + 30, 18 * 60 + 30],
    3: [9 * 60 + 30, 14 * 60, 19 * 60 + 30],
  };

  /// Textos de la notificación de la espera para desactivar:
  /// [0–15 min, 15–30 min, 30–45 min, espera cumplida].
  List<String> disableNoticeTexts(DateTime requestedAt) {
    final days = streakDays;
    final racha = days == 1 ? '1 día' : '$days días';
    final reason = reasons.isEmpty ? null : reasons[requestedAt.minute % reasons.length];
    final recuerda = reason == null ? 'Recuerda por qué empezaste.' : 'Recuerda por qué empezaste: “$reason”.';
    final mins = confirmWindow.inMinutes;
    return [
      'Pediste desactivar la protección. ¿Seguro que quieres continuar? Llevas $racha de racha.',
      'Ya pasaron 15 minutos. ¿Cómo te sientes ahora? Muchas veces las ganas ya se fueron.',
      'Faltan pocos minutos. $recuerda Aún puedes mantener la protección.',
      'La espera terminó. Si de verdad lo necesitas, confirma en Focus en los próximos $mins minutos. '
          'Si no, toca «Mantener la protección».',
    ];
  }

  // ---------------- Escudo avanzado ----------------

  /// Envía al servicio nativo la configuración y la ventana en la que
  /// (tras la espera) se permite entrar a los ajustes para desactivar Focus.
  Future<void> _syncGuard() async {
    final req = disableRequestedAt;
    await blocker.setDisableRequest(
      req,
      notice: req == null ? const [] : disableNoticeTexts(req),
      openFrom: req?.add(disableDelay),
      openUntil: req?.add(disableDelay + confirmWindow),
    );
    await blocker.setGuardConfig(
      keywords: customKeywords,
      apps: {for (final a in blockedApps.values) a.package: a.nightOnly ? 'night' : 'always'},
      nightStart: nightStart,
      nightEnd: nightEnd,
      openFrom: req?.add(disableDelay),
      openUntil: req?.add(disableDelay + confirmWindow),
    );
  }

  Future<void> _saveGuard() async {
    await _prefs.setStringList(_kKeywords, customKeywords);
    await _prefs.setString(_kBlockedApps, jsonEncode(blockedApps.map((k, v) => MapEntry(k, v.toJson()))));
    await _prefs.setInt(_kNightStart, nightStart);
    await _prefs.setInt(_kNightEnd, nightEnd);
    await _syncGuard();
    notifyListeners();
  }

  /// Devuelve false si la palabra es demasiado corta.
  Future<bool> addKeyword(String input) async {
    final k = input.trim().toLowerCase();
    if (k.length < 3) return false;
    if (!customKeywords.contains(k)) {
      customKeywords = [...customKeywords, k]..sort();
      await _saveGuard();
    }
    return true;
  }


  Future<void> setBlockedApp(String package, String label, {required bool nightOnly}) async {
    blockedApps = {...blockedApps, package: BlockedApp(package: package, label: label, nightOnly: nightOnly)};
    await _saveGuard();
  }

  Future<void> removeBlockedApp(String package) async {
    blockedApps = Map.of(blockedApps)..remove(package);
    await _saveGuard();
  }

  Future<void> setNightSchedule(int start, int end) async {
    nightStart = start;
    nightEnd = end;
    await _saveGuard();
  }

  // ---------------- Dominios personalizados ----------------

  static String? normalizeDomain(String input) {
    var d = input.trim().toLowerCase();
    d = d.replaceFirst(RegExp(r'^[a-z]+://'), '');
    d = d.split('/').first.split('?').first.split(':').first;
    if (d.startsWith('www.')) d = d.substring(4);
    if (!RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(d)) return null;
    return d;
  }

  /// Devuelve false si el texto no es un dominio válido.
  Future<bool> addCustomDomain(String input) async {
    final d = normalizeDomain(input);
    if (d == null) return false;
    if (!customDomains.contains(d)) {
      customDomains = [...customDomains, d]..sort();
      await _syncDomains();
    }
    return true;
  }

  Future<void> removeCustomDomain(String domain) async {
    customDomains = customDomains.where((d) => d != domain).toList();
    await _syncDomains();
  }

  Future<void> _syncDomains() async {
    await _prefs.setStringList(_kCustom, customDomains);
    await blocker.setCustomDomains(customDomains);
    notifyListeners();
  }
}
