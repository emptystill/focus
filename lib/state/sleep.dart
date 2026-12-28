import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/blocker_service.dart';

/// Horario de sueño: modo noche y despertador con código QR.
class SleepSettings {
  const SleepSettings({
    this.enabled = false,
    this.bed = 23 * 60,
    this.wake = 7 * 60,
    this.days = const {1, 2, 3, 4, 5, 6, 7},
    this.night = true,
    this.alarm = true,
    this.code = '',
    this.backup = '',
    this.allow = const {},
  });

  final bool enabled;

  /// Minutos desde medianoche.
  final int bed;
  final int wake;

  /// Días en que suena la alarma (1 = lunes … 7 = domingo). El modo noche es la noche anterior.
  final Set<int> days;
  final bool night;
  final bool alarm;

  /// Contenido del QR y código de respaldo (impreso debajo).
  final String code;
  final String backup;

  /// Apps permitidas en el modo noche, además de lo esencial: paquete -> nombre.
  final Map<String, String> allow;

  /// Duración de la noche en minutos.
  int get nightMinutes => ((wake - bed) % 1440 + 1440) % 1440;

  SleepSettings copyWith({
    bool? enabled,
    int? bed,
    int? wake,
    Set<int>? days,
    bool? night,
    bool? alarm,
    String? code,
    String? backup,
    Map<String, String>? allow,
  }) =>
      SleepSettings(
        enabled: enabled ?? this.enabled,
        bed: bed ?? this.bed,
        wake: wake ?? this.wake,
        days: days ?? this.days,
        night: night ?? this.night,
        alarm: alarm ?? this.alarm,
        code: code ?? this.code,
        backup: backup ?? this.backup,
        allow: allow ?? this.allow,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'bed': bed,
        'wake': wake,
        'days': (days.toList()..sort()),
        'night': night,
        'alarm': alarm,
        'code': code,
        'backup': backup,
        'allow': allow,
      };

  /// Lo que necesita el servicio nativo.
  String nativeJson() => jsonEncode({
        ...toJson(),
        'allow': allow.keys.toList(),
      });

  factory SleepSettings.fromJson(Map<String, dynamic> j) => SleepSettings(
        enabled: j['enabled'] as bool? ?? false,
        bed: (j['bed'] as num?)?.toInt() ?? 23 * 60,
        wake: (j['wake'] as num?)?.toInt() ?? 7 * 60,
        days: {for (final d in (j['days'] as List? ?? const [])) (d as num).toInt()},
        night: j['night'] as bool? ?? true,
        alarm: j['alarm'] as bool? ?? true,
        code: j['code'] as String? ?? '',
        backup: j['backup'] as String? ?? '',
        allow: {for (final e in (j['allow'] as Map? ?? const {}).entries) e.key as String: e.value as String},
      );

  /// Minutos (0–720) que [to] va por detrás de [from]: "más tarde".
  static int _later(int from, int to) {
    final d = ((to - from) % 1440 + 1440) % 1440;
    return d <= 720 ? d : 0;
  }

  /// ¿El cambio de [from] a [to] relaja el horario? Entonces necesita la espera.
  static bool isWeaker(SleepSettings from, SleepSettings to) {
    if (!from.enabled) return false; // aún no está en marcha: se configura libremente
    if (!to.enabled) return true;
    if (from.night && !to.night) return true;
    if (from.alarm && !to.alarm) return true;
    if (from.days.difference(to.days).isNotEmpty) return true;
    if (to.allow.keys.any((k) => !from.allow.containsKey(k))) return true;
    if (to.night && _later(from.bed, to.bed) > 0) return true; // acostarse más tarde
    if (to.alarm && _later(from.wake, to.wake) > 0) return true; // levantarse más tarde
    // Sin alarma, despertar antes acorta el modo noche.
    if (!to.alarm && to.night && _later(to.wake, from.wake) > 0) return true;
    return false;
  }
}

/// Una mañana registrada por el teléfono.
class WakeRecord {
  WakeRecord({required this.day, required this.alarm, this.stop, this.confirmed, required this.missed, required this.onTime, required this.blocked});

  final String day;
  final DateTime alarm;
  final DateTime? stop;
  final DateTime? confirmed;
  final bool missed;
  final bool onTime;

  /// Veces que intentaste abrir una app bloqueada esa noche.
  final int blocked;

  Duration? get toStop => stop?.difference(alarm);

  static DateTime? _ts(Object? v) {
    final n = (v as num?)?.toInt() ?? 0;
    return n > 0 ? DateTime.fromMillisecondsSinceEpoch(n) : null;
  }

  factory WakeRecord.fromJson(Map<String, dynamic> j) => WakeRecord(
        day: j['day'] as String? ?? '',
        alarm: _ts(j['alarm']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        stop: _ts(j['stop']),
        confirmed: _ts(j['confirmed']),
        missed: j['missed'] as bool? ?? false,
        onTime: j['onTime'] as bool? ?? false,
        blocked: (j['blocked'] as num?)?.toInt() ?? 0,
      );
}

/// Estado en el teléfono: si suena, la próxima alarma, la noche y el registro.
class SleepStatus {
  const SleepStatus({
    this.ringing,
    this.nextWake,
    this.nightActive = false,
    this.nightUntil,
    this.fullScreenOk = true,
    this.log = const [],
  });

  /// 'wake' (escanear el QR), 'check' ("¿sigues despierto?") o null.
  final String? ringing;
  final DateTime? nextWake;
  final bool nightActive;
  final DateTime? nightUntil;
  final bool fullScreenOk;
  final List<WakeRecord> log;

  factory SleepStatus.fromMap(Map<dynamic, dynamic> m) {
    DateTime? ts(Object? v) {
      final n = (v as num?)?.toInt() ?? 0;
      return n > 0 ? DateTime.fromMillisecondsSinceEpoch(n) : null;
    }

    var log = <WakeRecord>[];
    try {
      log = [
        for (final e in jsonDecode(m['log'] as String? ?? '[]') as List) WakeRecord.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (_) {}
    return SleepStatus(
      ringing: m['ringing'] as String?,
      nextWake: ts(m['nextWake']),
      nightActive: m['nightActive'] as bool? ?? false,
      nightUntil: ts(m['nightUntil']),
      fullScreenOk: m['fullScreenOk'] as bool? ?? true,
      log: log,
    );
  }
}

class SleepController extends ChangeNotifier {
  SleepController(this._prefs, this._blocker, {this.onSchedule}) {
    _load();
  }

  static const _kSettings = 'sleep_settings';
  static const _kPending = 'sleep_pending';
  static const _kPendingAt = 'sleep_pending_at';

  /// Espera para relajar el horario y margen para confirmarlo (como al desactivar la protección).
  static const wait = Duration(minutes: 45);
  static const confirmWindow = Duration(minutes: 10);

  final SharedPreferences _prefs;
  final BlockerService _blocker;

  /// Avisa del horario (para el bloqueo de apps "Solo de noche").
  final void Function(int bed, int wake)? onSchedule;

  SleepSettings settings = const SleepSettings();
  SleepSettings? pending;
  DateTime? pendingAt;
  SleepStatus status = const SleepStatus();

  bool get supported => _blocker.isSupported && !_blocker.isWindows;

  String? get ringing => status.ringing;

  void _load() {
    try {
      final s = _prefs.getString(_kSettings);
      if (s != null) settings = SleepSettings.fromJson(jsonDecode(s) as Map<String, dynamic>);
      final p = _prefs.getString(_kPending);
      final at = _prefs.getString(_kPendingAt);
      if (p != null && at != null) {
        pending = SleepSettings.fromJson(jsonDecode(p) as Map<String, dynamic>);
        pendingAt = DateTime.tryParse(at);
      }
    } catch (_) {}
    if (settings.code.isEmpty) {
      // Se guarda ya: el QR que imprimas tiene que seguir sirviendo.
      settings = settings.copyWith(code: newCode(), backup: newBackup());
      unawaited(_prefs.setString(_kSettings, jsonEncode(settings.toJson())));
    }
  }

  /// Envía la configuración y lee el estado del teléfono.
  Future<void> start() async {
    if (!supported) return;
    await _sync();
  }

  static final _rand = Random.secure();

  static String newCode() =>
      'focus-wake:${List.generate(16, (_) => _rand.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';

  /// 8 caracteres sin los que se confunden (0/O, 1/I).
  static String newBackup() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final s = List.generate(8, (_) => chars[_rand.nextInt(chars.length)]).join();
    return '${s.substring(0, 4)}-${s.substring(4)}';
  }

  // ---------------- Cambios ----------------

  /// Lo que se está editando: el cambio pendiente o el actual.
  SleepSettings get draft => pending ?? settings;

  Duration pendingRemaining(DateTime now) {
    final at = pendingAt;
    if (at == null) return Duration.zero;
    final r = at.add(wait).difference(now);
    return r.isNegative ? Duration.zero : r;
  }

  bool canApplyPending(DateTime now) => pending != null && pendingRemaining(now) == Duration.zero;

  /// true = aplicado ya; false = relaja el horario y queda pendiente 45 min.
  Future<bool> update(SleepSettings next) async {
    if (SleepSettings.isWeaker(settings, next)) {
      pending = next;
      pendingAt = DateTime.now();
      await _prefs.setString(_kPending, jsonEncode(next.toJson()));
      await _prefs.setString(_kPendingAt, pendingAt!.toIso8601String());
      notifyListeners();
      return false;
    }
    await _apply(next);
    return true;
  }

  Future<void> applyPending() async {
    final p = pending;
    if (p == null || !canApplyPending(DateTime.now())) return;
    await _apply(p);
  }

  Future<void> cancelPending() async {
    pending = null;
    pendingAt = null;
    await _prefs.remove(_kPending);
    await _prefs.remove(_kPendingAt);
    notifyListeners();
  }

  /// Pasó el margen sin confirmar: el impulso se fue solo.
  void expireIfNeeded(DateTime now) {
    final at = pendingAt;
    if (at != null && now.isAfter(at.add(wait + confirmWindow))) unawaited(cancelPending());
  }

  Future<void> _apply(SleepSettings next) async {
    settings = next;
    pending = null;
    pendingAt = null;
    await _prefs.setString(_kSettings, jsonEncode(next.toJson()));
    await _prefs.remove(_kPending);
    await _prefs.remove(_kPendingAt);
    if (next.enabled) onSchedule?.call(next.bed, next.wake);
    await _sync();
  }

  /// Para la copia de seguridad.
  String get logJson => jsonEncode([
        for (final r in status.log)
          {
            'day': r.day,
            'alarm': r.alarm.millisecondsSinceEpoch,
            if (r.stop != null) 'stop': r.stop!.millisecondsSinceEpoch,
            if (r.confirmed != null) 'confirmed': r.confirmed!.millisecondsSinceEpoch,
            if (r.missed) 'missed': true,
            'blocked': r.blocked,
          },
      ]);

  static const backupKeys = {_kSettings, _kPending, _kPendingAt};

  /// Restaurar una copia sin saltarse la espera: si relaja el horario actual,
  /// queda pendiente 45 min. En un teléfono donde Sueño no está activado se
  /// aplica ya (con el mismo código QR que tienes impreso).
  Future<void> restore(String? settingsJson) async {
    if (settingsJson == null) return;
    final SleepSettings incoming;
    try {
      incoming = SleepSettings.fromJson(jsonDecode(settingsJson) as Map<String, dynamic>);
    } catch (_) {
      return;
    }
    if (incoming.code.isEmpty) return;
    await update(incoming);
  }

  /// Código nuevo (el QR anterior deja de servir). No relaja nada: se aplica ya.
  Future<void> regenerateCode() async {
    final code = newCode(), backup = newBackup();
    settings = settings.copyWith(code: code, backup: backup);
    if (pending != null) pending = pending!.copyWith(code: code, backup: backup);
    await _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
    if (pending != null) await _prefs.setString(_kPending, jsonEncode(pending!.toJson()));
    await _sync();
  }

  Future<void> _sync() async {
    if (!supported) return;
    await _blocker.setSleepConfig(settings.nativeJson());
    await refresh();
  }

  // ---------------- Teléfono ----------------

  Future<void> refresh() async {
    if (!supported) return;
    final m = await _blocker.getSleepState();
    if (m == null) return;
    status = SleepStatus.fromMap(m);
    notifyListeners();
  }

  /// QR escaneado o código de respaldo escrito.
  Future<bool> submitCode(String code) async {
    final ok = await _blocker.submitWakeCode(code);
    await refresh();
    return ok;
  }

  Future<void> confirmAwake() async {
    await _blocker.confirmAwake();
    await refresh();
  }

  /// ¿Coincide con tu QR? (para probarlo antes de la noche).
  bool matchesCode(String scanned) {
    String norm(String s) => s.trim().toUpperCase().replaceAll(' ', '').replaceAll('-', '');
    return scanned.trim() == settings.code || norm(scanned) == norm(settings.backup);
  }

  /// Mañanas seguidas despertando a tiempo (la más reciente primero).
  int get streak {
    var n = 0;
    for (final r in status.log.reversed) {
      if (!r.onTime) break;
      n++;
    }
    return n;
  }
}
