import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/services/guard_alerts.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 24, 10);

  GuardAlertCheck check({
    DateTime? now,
    bool installed = true,
    bool protectionOn = true,
    DateTime? lastRun,
    List<GuardTamper> tamper = const [],
    DateTime? seenUntil,
    bool staleNotified = false,
    DateTime? staleSince,
  }) =>
      checkGuardAlerts(
        now: now ?? t0,
        installed: installed,
        protectionOn: protectionOn,
        lastRun: lastRun ?? t0,
        tamper: tamper,
        seenUntil: seenUntil,
        staleNotified: staleNotified,
        staleSince: staleSince,
      );

  test('lee la lista del guardián y la ordena', () {
    final list = GuardTamper.parse([
      {'at': '2026-12-24T10:05:00Z', 'what': 'hosts'},
      {'at': 'mal', 'what': 'dns'},
      {'at': '2026-12-24T10:01:00Z', 'what': 'dns'},
      'basura',
    ]);
    expect(list.map((e) => e.what), ['dns', 'hosts']);
    expect(GuardTamper.parse(null), isEmpty);
  });

  test('la primera vez no avisa de lo anterior', () {
    final r = check(tamper: [GuardTamper(t0.subtract(const Duration(days: 2)), 'dns')], seenUntil: null);
    expect(r.alerts, isEmpty);
    expect(r.seenUntil, t0.subtract(const Duration(days: 2)));
  });

  test('avisa una vez de lo nuevo, sin repetir tipos', () {
    final seen = t0.subtract(const Duration(hours: 1));
    final tamper = [
      GuardTamper(t0.subtract(const Duration(hours: 2)), 'firewall'),
      GuardTamper(t0.subtract(const Duration(minutes: 30)), 'dns'),
      GuardTamper(t0.subtract(const Duration(minutes: 20)), 'hosts'),
      GuardTamper(t0.subtract(const Duration(minutes: 5)), 'dns'),
    ];
    final r = check(tamper: tamper, seenUntil: seen);
    expect(r.alerts, hasLength(1));
    expect(r.alerts.single.body, contains('DNS'));
    expect(r.alerts.single.body, contains('hosts'));
    expect(r.alerts.single.body, isNot(contains('firewall')));
    expect(r.seenUntil, t0.subtract(const Duration(minutes: 5)));

    final again = check(tamper: tamper, seenUntil: r.seenUntil);
    expect(again.alerts, isEmpty);
  });

  test('guardián parado: espera 3 min despierto y avisa una sola vez', () {
    final old = t0.subtract(const Duration(minutes: 30));
    final first = check(lastRun: old);
    expect(first.alerts, isEmpty, reason: 'recién visto: puede ser que el PC acabe de despertar');
    expect(first.staleSince, t0);

    final later = check(now: t0.add(const Duration(minutes: 3)), lastRun: old, staleSince: first.staleSince);
    expect(later.alerts.single.title, contains('no está funcionando'));
    expect(later.staleNotified, isTrue);

    final repeat = check(
        now: t0.add(const Duration(minutes: 10)), lastRun: old, staleSince: first.staleSince, staleNotified: true);
    expect(repeat.alerts, isEmpty);

    final back = check(now: t0.add(const Duration(minutes: 11)), lastRun: t0.add(const Duration(minutes: 11)),
        staleNotified: true);
    expect(back.staleNotified, isFalse);
    expect(back.staleSince, isNull);
  });

  test('sin protección o sin guardián no avisa de que está parado', () {
    final old = t0.subtract(const Duration(hours: 2));
    expect(check(protectionOn: false, lastRun: old, staleSince: t0.subtract(const Duration(hours: 1))).alerts, isEmpty);
    expect(check(installed: false, lastRun: old, staleSince: t0.subtract(const Duration(hours: 1))).alerts, isEmpty);
  });
}
