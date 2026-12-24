import 'insights.dart';

/// Números de 7 días (la semana que se resume o la anterior, para comparar).
class WeekNumbers {
  const WeekNumbers({
    required this.urges,
    required this.relapses,
    required this.committedDays,
    required this.reviewedDays,
    required this.blocks,
    required this.focusMinutes,
    required this.workouts,
    this.avgMood,
  });

  /// Tentaciones superadas (registradas en el SOS o en la revisión).
  final int urges;
  final int relapses;

  /// Días con el compromiso de la mañana / con la revisión de la noche.
  final int committedDays;
  final int reviewedDays;

  /// Sitios bloqueados por la protección.
  final int blocks;

  /// Minutos del modo concentración (Windows).
  final int focusMinutes;

  /// Días con entrenamiento (Mi Rutina, Android).
  final int workouts;

  /// Ánimo medio de las revisiones (1–5).
  final double? avgMood;
}

/// Un día de la semana resumida.
class WeekDay {
  const WeekDay({required this.date, required this.clean, required this.checkIn, required this.future});
  final DateTime date;

  /// Sin recaídas ese día.
  final bool clean;

  /// Hizo el compromiso o la revisión.
  final bool checkIn;

  /// Aún no ha llegado (la semana en curso).
  final bool future;
}

class WeeklySummary {
  const WeeklySummary({
    required this.from,
    required this.to,
    required this.week,
    required this.previous,
    required this.days,
    required this.streak,
    this.topTrigger,
  });

  /// Lunes 00:00 de la semana y lunes siguiente (exclusivo).
  final DateTime from;
  final DateTime to;
  final WeekNumbers week;
  final WeekNumbers previous;
  final List<WeekDay> days;

  /// Racha actual (al momento de calcular).
  final Duration streak;

  /// El detonante más repetido de la semana (impulsos y recaídas).
  final String? topTrigger;

  bool get cleanWeek => week.relapses == 0;

  /// Mensaje de cierre según cómo fue la semana. Sin juzgar.
  String get message {
    if (week.relapses == 0 && week.urges > 0) {
      return 'Semana limpia y venciste ${week.urges} ${week.urges == 1 ? 'tentación' : 'tentaciones'}. Eso es fuerza real.';
    }
    if (week.relapses == 0) return 'Semana limpia. Cada día así hace la siguiente más fácil.';
    if (week.relapses < previous.relapses) {
      return 'Hubo tropiezos, pero menos que la semana pasada. Vas en la dirección correcta.';
    }
    return 'Fue una semana difícil. Lo importante es lo que haces ahora: mira tu detonante y prepárate para él.';
  }

  /// [now]: momento del cálculo. La semana es de lunes a domingo; si es lunes antes
  /// de las 12:00 se resume la semana que acaba de terminar.
  static WeeklySummary compute({
    required DateTime now,
    required DateTime streakStart,
    required List<({DateTime date, List<String> triggers})> relapses,
    required List<UrgeEvent> urges,
    required Map<String, CheckIn> checkIns,
    required List<DateTime> blocks,
    required Map<String, int> focusHistory,
    required List<String> workoutDates,
  }) {
    var monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    if (now.weekday == DateTime.monday && now.hour < 12) {
      monday = DateTime(monday.year, monday.month, monday.day - 7);
    }
    final from = monday;
    final to = DateTime(from.year, from.month, from.day + 7);
    final prevFrom = DateTime(from.year, from.month, from.day - 7);

    WeekNumbers numbers(DateTime a, DateTime b) {
      bool inside(DateTime d) => !d.isBefore(a) && d.isBefore(b);
      final keys = [for (var i = 0; i < 7; i++) dayKey(DateTime(a.year, a.month, a.day + i))];
      final days = [for (final k in keys) if (checkIns[k] != null) checkIns[k]!];
      final moods = [for (final c in days) if (c.reviewed && c.mood != null) c.mood!];
      return WeekNumbers(
        urges: urges.where((u) => inside(u.date)).length,
        relapses: relapses.where((r) => inside(r.date)).length,
        committedDays: days.where((c) => c.committed).length,
        reviewedDays: days.where((c) => c.reviewed).length,
        blocks: blocks.where(inside).length,
        focusMinutes: keys.fold(0, (s, k) => s + (focusHistory[k] ?? 0)),
        workouts: workoutDates.where(keys.contains).length,
        avgMood: moods.isEmpty ? null : moods.reduce((x, y) => x + y) / moods.length,
      );
    }

    final today = DateTime(now.year, now.month, now.day);
    final days = <WeekDay>[];
    for (var i = 0; i < 7; i++) {
      final d = DateTime(from.year, from.month, from.day + i);
      final next = DateTime(d.year, d.month, d.day + 1);
      final c = checkIns[dayKey(d)];
      days.add(WeekDay(
        date: d,
        clean: !relapses.any((r) => !r.date.isBefore(d) && r.date.isBefore(next)),
        checkIn: c != null && (c.committed || c.reviewed),
        future: d.isAfter(today),
      ));
    }

    final counts = <String, int>{};
    void count(DateTime d, List<String> triggers) {
      if (d.isBefore(from) || !d.isBefore(to)) return;
      for (final t in triggers) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }

    for (final u in urges) {
      count(u.date, u.triggers);
    }
    for (final r in relapses) {
      count(r.date, r.triggers);
    }
    String? top;
    if (counts.isNotEmpty) {
      top = (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    }

    final streak = now.difference(streakStart);
    return WeeklySummary(
      from: from,
      to: to,
      week: numbers(from, to),
      previous: numbers(prevFrom, from),
      days: days,
      streak: streak.isNegative ? Duration.zero : streak,
      topTrigger: top,
    );
  }
}
