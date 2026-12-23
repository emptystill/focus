import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/data/milestones.dart';

void main() {
  test('streakTitle formatea horas y días', () {
    expect(streakTitle(const Duration(minutes: 20)), '🔥 Tu racha está empezando');
    expect(streakTitle(const Duration(hours: 1)), '🔥 1 hora de racha');
    expect(streakTitle(const Duration(hours: 5)), '🔥 5 horas de racha');
    expect(streakTitle(const Duration(days: 1)), '🔥 1 día de racha');
    expect(streakTitle(const Duration(days: 3, hours: 5)), '🔥 3 días y 5 horas de racha');
    expect(streakTitle(const Duration(days: 2, hours: 1)), '🔥 2 días y 1 hora de racha');
  });

  test('los logros van en orden y sin repetir', () {
    final hours = kStreakNotices.map((m) => m.hours).toList();
    for (var i = 1; i < hours.length; i++) {
      expect(hours[i], greaterThan(hours[i - 1]));
    }
    expect(hours.first, 12);
    expect(kStreakNotices.last.title, contains('10 años'));
  });
}
