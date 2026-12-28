import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/screens/steps_screen.dart' show formatKm, formatSteps;
import 'package:focus_app/services/blocker_service.dart';
import 'package:focus_app/state/body.dart';
import 'package:focus_app/state/steps.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late StepsController steps;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    steps = StepsController(await SharedPreferences.getInstance(), BlockerService());
  });

  test('largo de paso con la altura de Mi Rutina', () {
    expect(StepsController.strideFromHeight(175, 'hombre'), 73);
    expect(StepsController.strideFromHeight(160, 'mujer'), 66);
    expect(StepsController.strideFromHeight(null, null), isNull);
    expect(StepsController.strideFromHeight(80, 'hombre'), isNull, reason: 'altura imposible');
    final body = BodySummary(hasProfile: true, workoutDates: const [], weekGoal: 3, height: 175, sex: 'hombre');
    expect(steps.stride(body), 73);
    expect(steps.stride(null), StepsController.defaultStride);
  });

  test('el largo elegido a mano manda sobre la altura', () async {
    final body = BodySummary(hasProfile: true, workoutDates: const [], weekGoal: 3, height: 175, sex: 'hombre');
    await steps.setStride(80);
    expect(steps.stride(body), 80);
    await steps.setStride(null);
    expect(steps.stride(body), 73);
  });

  test('kilómetros y formato', () {
    expect(StepsController.km(10000, 73), closeTo(7.3, 0.001));
    expect(formatKm(7.3), '7,3 km');
    expect(formatKm(0.456), '0,46 km');
    expect(formatSteps(8234), '8.234');
    expect(formatSteps(12345678), '12.345.678');
    expect(formatSteps(0), '0');
  });

  test('racha de días cumpliendo la meta', () async {
    await steps.setGoal(8000);
    final now = DateTime(2026, 12, 28, 18);
    steps.days = {'2026-12-25': 9000, '2026-12-26': 8000, '2026-12-27': 12000, '2026-12-28': 3000};
    expect(steps.streak(now), 3, reason: 'hoy aún no se cumple, pero no rompe la racha');
    steps.days = {...steps.days, '2026-12-28': 8500};
    expect(steps.streak(now), 4);
    steps.days = {'2026-12-26': 9000, '2026-12-28': 9000};
    expect(steps.streak(now), 1, reason: 'el 27 sin cumplir corta la racha');
    expect(steps.lastDays(now, 7).length, 7);
    expect(steps.lastDays(now, 7).last.$2, 9000);
  });
}
