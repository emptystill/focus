/// Modelos y cálculos del paquete 3: revisión diaria, detonantes y horas de riesgo.
library;

/// Detonantes que el usuario puede marcar (emoji, nombre).
const List<(String, String)> kTriggers = [
  ('😐', 'Aburrimiento'),
  ('😣', 'Estrés'),
  ('🫥', 'Soledad'),
  ('😴', 'Cansancio'),
  ('🛏️', 'De noche en la cama'),
  ('📱', 'Redes sociales'),
  ('😟', 'Ansiedad'),
  ('😔', 'Tristeza'),
  ('💢', 'Discusión o enojo'),
  ('🍺', 'Alcohol'),
];

String triggerEmoji(String name) =>
    kTriggers.firstWhere((t) => t.$2 == name, orElse: () => ('•', name)).$1;

const List<String> kWeekdayShort = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const List<String> kWeekdayPlural = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábados', 'domingos',
];

/// Franjas de 4 horas del día.
const List<String> kBlockLabels = ['0–4', '4–8', '8–12', '12–16', '16–20', '20–24'];

/// Una tentación superada.
class UrgeEvent {
  UrgeEvent({required this.date, this.triggers = const []});

  final DateTime date;
  final List<String> triggers;

  Map<String, dynamic> toJson() => {'date': date.toIso8601String(), 'triggers': triggers};

  factory UrgeEvent.fromJson(Map<String, dynamic> j) => UrgeEvent(
        date: DateTime.parse(j['date'] as String),
        triggers: (j['triggers'] as List<dynamic>? ?? []).cast<String>(),
      );
}

/// Revisión de un día: compromiso de la mañana y repaso de la noche.
class CheckIn {
  CheckIn({
    this.committedAt,
    this.plan = '',
    this.reviewedAt,
    this.mood,
    this.energy,
    this.urges,
    this.note = '',
  });

  DateTime? committedAt;
  String plan;
  DateTime? reviewedAt;

  /// Valores de 1 a 5.
  int? mood;
  int? energy;
  int? urges;
  String note;

  bool get committed => committedAt != null;
  bool get reviewed => reviewedAt != null;

  Map<String, dynamic> toJson() => {
        'committedAt': committedAt?.toIso8601String(),
        'plan': plan,
        'reviewedAt': reviewedAt?.toIso8601String(),
        'mood': mood,
        'energy': energy,
        'urges': urges,
        'note': note,
      };

  factory CheckIn.fromJson(Map<String, dynamic> j) => CheckIn(
        committedAt: j['committedAt'] == null ? null : DateTime.tryParse(j['committedAt'] as String),
        plan: j['plan'] as String? ?? '',
        reviewedAt: j['reviewedAt'] == null ? null : DateTime.tryParse(j['reviewedAt'] as String),
        mood: (j['mood'] as num?)?.toInt(),
        energy: (j['energy'] as num?)?.toInt(),
        urges: (j['urges'] as num?)?.toInt(),
        note: j['note'] as String? ?? '',
      );
}

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Momento de riesgo: día de la semana (0 = lunes) y franja de 4 h (0..5).
class RiskSlot {
  const RiskSlot(this.weekday, this.block, this.count);

  final int weekday;
  final int block;
  final int count;

  String get label => 'Los ${kWeekdayPlural[weekday]} de ${block * 4}:00 a ${block * 4 + 4}:00';
}

/// Patrones a partir de tentaciones, recaídas y bloqueos.
class Insights {
  Insights({
    required List<UrgeEvent> urges,
    required List<DateTime> relapseDates,
    required List<List<String>> relapseTriggers,
    required List<DateTime> blocks,
    List<String> workoutDates = const [],
    DateTime? today,
  }) {
    final moments = <DateTime>[
      ...urges.map((u) => u.date),
      ...relapseDates,
      ...blocks,
    ];
    total = moments.length;
    for (final m in moments) {
      final wd = m.weekday - 1;
      final b = m.hour ~/ 4;
      byBlock[b]++;
      byWeekday[wd]++;
      _grid[wd * 6 + b]++;
    }
    final counts = <String, int>{};
    for (final t in [...urges.expand((u) => u.triggers), ...relapseTriggers.expand((t) => t)]) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    topTriggers = counts.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    trainingEffect = _trainingEffect(moments, workoutDates, today ?? DateTime.now());
  }

  /// Diferencia de momentos difíciles entre días con y sin entrenamiento
  /// (p. ej. 0.4 = un 40 % menos los días que entrenas). Null si no hay datos suficientes.
  late final double? trainingEffect;

  static double? _trainingEffect(List<DateTime> moments, List<String> workoutDates, DateTime today) {
    if (workoutDates.isEmpty) return null;
    final trained = workoutDates.toSet();
    // Desde el primer entrenamiento, como mucho los últimos 60 días.
    final first = DateTime.parse('${workoutDates.first}T12:00:00');
    var start = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 59));
    if (first.isAfter(start)) start = DateTime(first.year, first.month, first.day);
    final perDay = <String, int>{};
    for (final m in moments) {
      perDay[dayKey(m)] = (perDay[dayKey(m)] ?? 0) + 1;
    }
    var trainedDays = 0, otherDays = 0, trainedEvents = 0, otherEvents = 0;
    for (var d = start; !d.isAfter(today); d = d.add(const Duration(days: 1))) {
      final k = dayKey(d);
      if (trained.contains(k)) {
        trainedDays++;
        trainedEvents += perDay[k] ?? 0;
      } else {
        otherDays++;
        otherEvents += perDay[k] ?? 0;
      }
    }
    if (trainedDays < 4 || otherDays < 4 || trainedEvents + otherEvents < 5 || otherEvents == 0) return null;
    return 1 - (trainedEvents / trainedDays) / (otherEvents / otherDays);
  }

  /// Mínimo de momentos para mostrar patrones.
  static const int minEvents = 3;

  late final int total;
  final List<int> byBlock = List.filled(6, 0);
  final List<int> byWeekday = List.filled(7, 0);
  final List<int> _grid = List.filled(42, 0);
  late final List<(String, int)> topTriggers;

  bool get hasEnoughData => total >= minEvents;

  /// Hasta [max] franjas con al menos 3 momentos, de mayor a menor.
  List<RiskSlot> riskSlots({int max = 2}) {
    final slots = <RiskSlot>[
      for (var i = 0; i < 42; i++)
        if (_grid[i] >= 3) RiskSlot(i ~/ 6, i % 6, _grid[i]),
    ]..sort((a, b) => b.count.compareTo(a.count));
    return slots.take(max).toList();
  }
}
