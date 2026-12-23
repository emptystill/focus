import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/state/insights.dart';

void main() {
  // 2026-12-20 es domingo.
  DateTime sunday(int hour) => DateTime(2026, 12, 20, hour, 15);

  test('agrupa por franja y día, y detecta la franja de riesgo', () {
    final ins = Insights(
      urges: [
        UrgeEvent(date: sunday(21), triggers: ['Soledad']),
        UrgeEvent(date: sunday(22), triggers: ['Soledad', 'Redes sociales']),
      ],
      relapseDates: [sunday(23)],
      relapseTriggers: [
        ['Soledad'],
      ],
      blocks: [DateTime(2026, 12, 21, 9)], // lunes por la mañana
    );

    expect(ins.total, 4);
    expect(ins.byBlock[5], 3); // 20–24
    expect(ins.byBlock[2], 1); // 8–12
    expect(ins.byWeekday[6], 3); // domingo
    expect(ins.byWeekday[0], 1); // lunes

    final risk = ins.riskSlots();
    expect(risk, hasLength(1));
    expect(risk.first.weekday, 6);
    expect(risk.first.block, 5);
    expect(risk.first.label, 'Los domingos de 20:00 a 24:00');

    expect(ins.topTriggers.first, ('Soledad', 3));
  });

  test('sin datos suficientes no hay franjas de riesgo', () {
    final ins = Insights(urges: [], relapseDates: [], relapseTriggers: [], blocks: [sunday(22)]);
    expect(ins.hasEnoughData, isFalse);
    expect(ins.riskSlots(), isEmpty);
  });
}
