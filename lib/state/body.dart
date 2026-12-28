import 'dart:convert';

import 'insights.dart';

/// Resumen de los datos de "Mi Rutina" que Focus usa (entrenamientos, agua, proteína).
/// Se lee del almacenamiento de Mi Rutina cada vez que esta guarda algo.
class BodySummary {
  BodySummary({
    required this.hasProfile,
    required this.workoutDates,
    required this.weekGoal,
    this.intakeDate,
    this.water = 0,
    this.protein = 0,
    this.height,
    this.sex,
  });

  /// Altura en cm y sexo ('hombre' / 'mujer') del perfil: para el largo del paso.
  final num? height;
  final String? sex;

  final bool hasProfile;

  /// Días con entrenamiento (yyyy-mm-dd), ordenados y sin repetir.
  final List<String> workoutDates;

  /// Días por semana del plan (perfil de Mi Rutina).
  final int weekGoal;

  final String? intakeDate;
  final num water;
  final num protein;

  static BodySummary? fromRutinaState(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final s = jsonDecode(raw) as Map<String, dynamic>;
      final profile = s['profile'] as Map<String, dynamic>?;
      final history = (s['history'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
      final dates = {for (final h in history) if (h['date'] is String) h['date'] as String}.toList()..sort();
      final intake = s['intake'] as Map<String, dynamic>?;
      return BodySummary(
        hasProfile: profile != null,
        workoutDates: dates,
        weekGoal: (profile?['dias'] as num?)?.toInt() ?? 3,
        intakeDate: intake?['date'] as String?,
        water: intake?['water'] as num? ?? 0,
        protein: intake?['protein'] as num? ?? 0,
        height: profile?['altura'] as num?,
        sex: profile?['sexo'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
        'hasProfile': hasProfile,
        'workoutDates': workoutDates,
        'weekGoal': weekGoal,
        'intakeDate': intakeDate,
        'water': water,
        'protein': protein,
        'height': height,
        'sex': sex,
      };

  factory BodySummary.fromJson(Map<String, dynamic> j) => BodySummary(
        hasProfile: j['hasProfile'] as bool? ?? false,
        workoutDates: (j['workoutDates'] as List<dynamic>? ?? []).cast<String>(),
        weekGoal: (j['weekGoal'] as num?)?.toInt() ?? 3,
        intakeDate: j['intakeDate'] as String?,
        water: j['water'] as num? ?? 0,
        protein: j['protein'] as num? ?? 0,
        height: j['height'] as num?,
        sex: j['sex'] as String?,
      );

  bool trainedOn(DateTime day) => workoutDates.contains(dayKey(day));

  static DateTime _monday(DateTime d) => DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));

  Map<String, int> get _perWeek {
    final m = <String, int>{};
    for (final d in workoutDates) {
      final k = dayKey(_monday(DateTime.parse('${d}T12:00:00')));
      m[k] = (m[k] ?? 0) + 1;
    }
    return m;
  }

  int thisWeek(DateTime now) => _perWeek[dayKey(_monday(now))] ?? 0;

  /// Semanas seguidas cumpliendo el objetivo (igual que en Mi Rutina).
  int weekStreak(DateTime now) {
    final per = _perWeek;
    var monday = _monday(now);
    var streak = (per[dayKey(monday)] ?? 0) >= weekGoal ? 1 : 0;
    while (true) {
      monday = monday.subtract(const Duration(days: 7));
      if ((per[dayKey(monday)] ?? 0) >= weekGoal) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }

  /// Agua y proteína de hoy (0 si Mi Rutina no tiene registro de hoy).
  (num, num) intakeOn(DateTime day) => intakeDate == dayKey(day) ? (water, protein) : (0, 0);
}
