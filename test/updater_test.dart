import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/services/updater.dart';
import 'package:focus_app/version.dart';

void main() {
  test('compara versiones', () {
    expect(Updater.isNewer('0.2.2', '0.2.1'), isTrue);
    expect(Updater.isNewer('v0.10.0', '0.9.9'), isTrue);
    expect(Updater.isNewer('1.0', '0.9.9'), isTrue);
    expect(Updater.isNewer('0.2.1', '0.2.1'), isFalse);
    expect(Updater.isNewer('0.2.0', '0.2.1'), isFalse);
    expect(Updater.isNewer('0.2.1+5', '0.2.1'), isFalse);
  });

  test('kAppVersion coincide con pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(r'^version:\s*([0-9.]+)\+', multiLine: true).firstMatch(pubspec);
    expect(m?.group(1), kAppVersion, reason: 'Usa tool/bump_version.ps1 para cambiar la versión.');
  });

  test('limpia las notas de la release', () {
    const md = '### Novedades\n\n- **Algo nuevo** con `código` y [enlace](https://x.y).\n\n## Descargas\n\n| a | b |';
    expect(Updater.plainNotes(md), 'Novedades\n\n• Algo nuevo con código y enlace.');
  });
}
