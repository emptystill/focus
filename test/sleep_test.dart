import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/state/sleep.dart';

void main() {
  const on = SleepSettings(enabled: true, bed: 23 * 60, wake: 7 * 60, code: 'x', backup: 'ABCD-EFGH');

  bool weaker(SleepSettings to) => SleepSettings.isWeaker(on, to);

  test('sin activar, todo se cambia al momento', () {
    const off = SleepSettings(enabled: false);
    expect(SleepSettings.isWeaker(off, off.copyWith(bed: 2 * 60, alarm: false)), isFalse);
    expect(SleepSettings.isWeaker(off, off.copyWith(enabled: true)), isFalse);
  });

  test('relajar el horario necesita la espera', () {
    expect(weaker(on.copyWith(enabled: false)), isTrue);
    expect(weaker(on.copyWith(night: false)), isTrue);
    expect(weaker(on.copyWith(alarm: false)), isTrue);
    expect(weaker(on.copyWith(days: {1, 2, 3})), isTrue);
    expect(weaker(on.copyWith(allow: {'com.whatsapp': 'WhatsApp'})), isTrue);
    expect(weaker(on.copyWith(bed: 23 * 60 + 30)), isTrue, reason: 'acostarse más tarde');
    expect(weaker(on.copyWith(bed: 60)), isTrue, reason: 'acostarse más tarde, pasada la medianoche');
    expect(weaker(on.copyWith(wake: 8 * 60)), isTrue, reason: 'levantarse más tarde');
  });

  test('endurecer el horario se aplica al momento', () {
    expect(weaker(on.copyWith(bed: 22 * 60)), isFalse);
    expect(weaker(on.copyWith(wake: 6 * 60)), isFalse);
    expect(weaker(on.copyWith(code: 'nuevo')), isFalse);
    final allowing = on.copyWith(allow: {'com.whatsapp': 'WhatsApp'});
    expect(SleepSettings.isWeaker(allowing, on), isFalse, reason: 'quitar una app permitida');
  });

  test('sin alarma, despertar antes acorta el modo noche', () {
    final noAlarm = on.copyWith(alarm: false);
    expect(SleepSettings.isWeaker(noAlarm, noAlarm.copyWith(wake: 6 * 60)), isTrue);
    expect(SleepSettings.isWeaker(noAlarm, noAlarm.copyWith(wake: 8 * 60)), isFalse);
  });

  test('duración de la noche y códigos', () {
    expect(on.nightMinutes, 8 * 60);
    expect(on.copyWith(bed: 1 * 60).nightMinutes, 6 * 60);
    expect(SleepController.newCode(), startsWith('focus-wake:'));
    expect(SleepController.newBackup(), matches(RegExp(r'^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$')));
  });

  test('guardar y leer', () {
    final s = on.copyWith(days: {1, 5}, allow: {'a.b': 'AB'});
    final back = SleepSettings.fromJson(s.toJson());
    expect(back.days, {1, 5});
    expect(back.allow, {'a.b': 'AB'});
    expect(back.bed, s.bed);
    expect(back.backup, 'ABCD-EFGH');
  });
}
