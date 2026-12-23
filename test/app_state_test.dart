import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/state/app_state.dart';

void main() {
  group('normalizeDomain', () {
    test('limpia URLs completas', () {
      expect(AppState.normalizeDomain('https://www.Ejemplo.com/ruta?x=1'), 'ejemplo.com');
      expect(AppState.normalizeDomain('  sub.ejemplo.org  '), 'sub.ejemplo.org');
      expect(AppState.normalizeDomain('ejemplo.com:8080'), 'ejemplo.com');
    });

    test('rechaza texto que no es dominio', () {
      expect(AppState.normalizeDomain('hola'), isNull);
      expect(AppState.normalizeDomain(''), isNull);
      expect(AppState.normalizeDomain('no es un dominio.com'), isNull);
    });
  });
}
