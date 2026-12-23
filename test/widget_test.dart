import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/utils/format.dart';

void main() {
  test('formatCountdown', () {
    expect(formatCountdown(const Duration(minutes: 45)), '45:00');
    expect(formatCountdown(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
  });
}
