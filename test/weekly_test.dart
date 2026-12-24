import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/screens/weekly_screen.dart';
import 'package:focus_app/state/app_state.dart';
import 'package:focus_app/state/insights.dart';
import 'package:focus_app/state/weekly.dart';
import 'package:focus_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Domingo 27/12/2026 a las 19:00: la semana es del lunes 21 al domingo 27.
  final sunday = DateTime(2026, 12, 27, 19);

  WeeklySummary compute({
    DateTime? now,
    List<({DateTime date, List<String> triggers})> relapses = const [],
    List<UrgeEvent> urges = const [],
    Map<String, CheckIn> checkIns = const {},
    Map<String, int> focus = const {},
    List<String> workouts = const [],
  }) =>
      WeeklySummary.compute(
        now: now ?? sunday,
        streakStart: DateTime(2026, 12, 20, 10),
        relapses: relapses,
        urges: urges,
        checkIns: checkIns,
        blocks: [DateTime(2026, 12, 22, 3), DateTime(2026, 12, 15, 3)],
        focusHistory: focus,
        workoutDates: workouts,
      );

  test('semana de lunes a domingo, comparada con la anterior', () {
    final s = compute(
      urges: [
        UrgeEvent(date: DateTime(2026, 12, 21, 23), triggers: ['Aburrimiento']),
        UrgeEvent(date: DateTime(2026, 12, 24, 1), triggers: ['Aburrimiento', 'Estrés']),
        UrgeEvent(date: DateTime(2026, 12, 18, 1), triggers: ['Soledad']),
        UrgeEvent(date: DateTime(2026, 12, 28, 1)), // la próxima semana
      ],
      checkIns: {
        '2026-12-21': CheckIn(committedAt: DateTime(2026, 12, 21, 9), reviewedAt: DateTime(2026, 12, 21, 22), mood: 4),
        '2026-12-22': CheckIn(committedAt: DateTime(2026, 12, 22, 9)),
        '2026-12-26': CheckIn(reviewedAt: DateTime(2026, 12, 26, 22), mood: 2),
        '2026-12-14': CheckIn(committedAt: DateTime(2026, 12, 14, 9)),
      },
      focus: {'2026-12-21': 50, '2026-12-27': 25, '2026-12-20': 90},
      workouts: ['2026-12-21', '2026-12-23', '2026-12-19'],
    );
    expect(s.from, DateTime(2026, 12, 21));
    expect(s.to, DateTime(2026, 12, 28));
    expect(s.week.urges, 2);
    expect(s.previous.urges, 1);
    expect(s.week.committedDays, 2);
    expect(s.week.reviewedDays, 2);
    expect(s.week.avgMood, 3);
    expect(s.week.focusMinutes, 75);
    expect(s.previous.focusMinutes, 90);
    expect(s.week.workouts, 2);
    expect(s.week.blocks, 1);
    expect(s.topTrigger, 'Aburrimiento');
    expect(s.cleanWeek, isTrue);
    expect(s.message, contains('Semana limpia'));
    expect(s.days.where((d) => d.checkIn).length, 3);
    expect(s.days.every((d) => d.clean && !d.future), isTrue);
  });

  test('recaídas: día marcado y mensaje sin juzgar', () {
    final s = compute(
      relapses: [(date: DateTime(2026, 12, 23, 2), triggers: ['Estrés'])],
    );
    expect(s.week.relapses, 1);
    expect(s.days[2].clean, isFalse);
    expect(s.days[3].clean, isTrue);
    expect(s.message, contains('difícil'));
  });

  test('a mitad de semana los días que faltan quedan por llegar', () {
    final s = compute(now: DateTime(2026, 12, 23, 12));
    expect(s.days.where((d) => d.future).length, 4);
  });

  test('el lunes por la mañana se resume la semana que terminó', () {
    expect(compute(now: DateTime(2026, 12, 28, 9)).from, DateTime(2026, 12, 21));
    expect(compute(now: DateTime(2026, 12, 28, 15)).from, DateTime(2026, 12, 28));
  });

  for (final size in [const Size(360, 700), const Size(420, 760)]) {
    testWidgets('la pantalla cabe en ${size.width.toInt()}×${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      late AppState state;
      await tester.runAsync(() async => state = await AppState.create());
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: WeeklyScreen(state: state)));
      await tester.pump();
      expect(find.text('Tu semana'), findsOneWidget);
      expect(find.text('Tentaciones superadas'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pump();
      expect(tester.takeException(), isNull);
      state.focus.dispose();
    });
  }
}
