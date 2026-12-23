import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/state/body.dart';
import 'package:focus_app/state/insights.dart';

void main() {
  // Miércoles 23/12/2026.
  final now = DateTime(2026, 12, 23, 20);

  final raw = jsonEncode({
    'profile': {'dias': 2},
    'history': [
      {'date': '2026-12-08'}, {'date': '2026-12-10'}, // semana del 7: 2 ✅
      {'date': '2026-12-15'}, {'date': '2026-12-17'}, // semana del 14: 2 ✅
      {'date': '2026-12-21'}, {'date': '2026-12-23'}, // esta semana: 2 ✅
      {'date': '2026-12-23'}, // repetido el mismo día
    ],
    'intake': {'date': '2026-12-23', 'water': 1500, 'protein': 90},
  });

  test('lee el estado de Mi Rutina', () {
    final b = BodySummary.fromRutinaState(raw)!;
    expect(b.hasProfile, isTrue);
    expect(b.weekGoal, 2);
    expect(b.workoutDates, hasLength(6));
    expect(b.thisWeek(now), 2);
    expect(b.weekStreak(now), 3);
    expect(b.trainedOn(now), isTrue);
    expect(b.intakeOn(now), (1500, 90));
    expect(b.intakeOn(now.add(const Duration(days: 1))), (0, 0));
  });

  test('datos inválidos no rompen nada', () {
    expect(BodySummary.fromRutinaState('no es json'), isNull);
    expect(BodySummary.fromRutinaState(null), isNull);
  });

  test('efecto del entrenamiento en los momentos difíciles', () {
    final trained = ['2026-12-01', '2026-12-03', '2026-12-05', '2026-12-07', '2026-12-09'];
    // Días sin entrenar: 2 momentos cada uno; días entrenados: ninguno.
    final moments = [
      for (final d in [2, 4, 6, 8]) ...[DateTime(2026, 12, d, 21), DateTime(2026, 12, d, 23)],
    ];
    final ins = Insights(
      urges: [for (final m in moments) UrgeEvent(date: m)],
      relapseDates: [],
      relapseTriggers: [],
      blocks: [],
      workoutDates: trained,
      today: DateTime(2026, 12, 10),
    );
    expect(ins.trainingEffect, closeTo(1.0, 0.001)); // 100 % menos los días que entrena
  });
}
