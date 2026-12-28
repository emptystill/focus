import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/blocker_service.dart';
import 'body.dart';
import 'insights.dart' show dayKey;

/// Pasos del día con el contador del teléfono (Android), meta y kilómetros.
class StepsController extends ChangeNotifier {
  StepsController(this._prefs, this._blocker) {
    reload();
  }

  /// Vuelve a leer la meta y el largo de paso (p. ej. tras restaurar una copia).
  void reload() {
    goal = _prefs.getInt(_kGoal) ?? 8000;
    strideOverride = _prefs.getInt(_kStride);
    notifyListeners();
  }

  /// Para la copia de seguridad.
  String get daysJson => jsonEncode(days);

  static const _kGoal = 'steps_goal';
  static const _kStride = 'steps_stride_cm';

  /// Largo de paso si no hay altura en Mi Rutina.
  static const defaultStride = 70;

  final SharedPreferences _prefs;
  final BlockerService _blocker;

  bool get supported => _blocker.isSupported && !_blocker.isWindows;

  bool loaded = false;

  /// El teléfono tiene contador de pasos.
  bool available = true;

  /// Permiso de "Actividad física" concedido.
  bool permitted = false;

  /// yyyy-mm-dd -> pasos.
  Map<String, int> days = const {};

  late int goal;

  /// Largo de paso elegido a mano (cm); null = calculado con la altura.
  int? strideOverride;

  bool get ready => supported && available && permitted;

  Future<void> refresh() async {
    if (!supported) return;
    final m = await _blocker.getSteps();
    if (m == null) return;
    available = m['available'] as bool? ?? false;
    permitted = m['permitted'] as bool? ?? false;
    try {
      final raw = jsonDecode(m['days'] as String? ?? '{}') as Map<String, dynamic>;
      days = {for (final e in raw.entries) e.key: (e.value as num).toInt()};
    } catch (_) {}
    loaded = true;
    notifyListeners();
  }

  Future<bool> requestPermission() async {
    final ok = await _blocker.requestStepsPermission();
    await refresh();
    return ok;
  }

  Future<void> setGoal(int value) async {
    goal = value.clamp(1000, 50000);
    await _prefs.setInt(_kGoal, goal);
    notifyListeners();
  }

  Future<void> setStride(int? cm) async {
    strideOverride = cm?.clamp(30, 150);
    if (strideOverride == null) {
      await _prefs.remove(_kStride);
    } else {
      await _prefs.setInt(_kStride, strideOverride!);
    }
    notifyListeners();
  }

  /// Largo de paso en cm calculado con la altura (≈ 41 % de la estatura).
  static int? strideFromHeight(num? heightCm, String? sex) {
    if (heightCm == null || heightCm < 120 || heightCm > 230) return null;
    return (heightCm * (sex == 'mujer' ? 0.413 : 0.415)).round();
  }

  int stride(BodySummary? body) => strideOverride ?? strideFromHeight(body?.height, body?.sex) ?? defaultStride;

  static double km(int steps, int strideCm) => steps * strideCm / 100000;

  int on(DateTime day) => days[dayKey(day)] ?? 0;

  /// Los últimos [n] días, del más antiguo a hoy.
  List<(DateTime, int)> lastDays(DateTime now, int n) => [
        for (var i = n - 1; i >= 0; i--)
          (DateTime(now.year, now.month, now.day - i), on(DateTime(now.year, now.month, now.day - i))),
      ];

  /// Días seguidos cumpliendo la meta. Hoy cuenta solo si ya la cumpliste.
  int streak(DateTime now) {
    var d = DateTime(now.year, now.month, now.day);
    var n = 0;
    if (on(d) >= goal) n++;
    while (true) {
      d = DateTime(d.year, d.month, d.day - 1);
      if (on(d) >= goal) {
        n++;
      } else {
        break;
      }
    }
    return n;
  }
}
