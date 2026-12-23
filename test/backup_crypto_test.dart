import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/services/backup_crypto.dart';

void main() {
  test('abre en Windows una copia cifrada en Android (mismo algoritmo que Backup.kt)', () {
    // Generado con javax.crypto AES/GCM/NoPadding, igual que Backup.kt.
    const fromAndroid =
        'Rk9DVVNCSzH+x2AtDsU7DNgajV4eILntBN4hSzJKDyIY2I1hJaqtkEFhy7XCM97MhjhbcSdoBuxguBqEStYvuxLn4s9P8nEC1nI3AZUMmAk=';
    expect(
      BackupCrypto.decrypt(base64.decode(fromAndroid)),
      '{"app":"focus","nota":"Hecho en Android ñ"}',
    );
  });

  test('ida y vuelta, y rechaza archivos modificados o ajenos', () {
    final data = BackupCrypto.encrypt('{"hola":"mundo"}');
    expect(BackupCrypto.decrypt(data), '{"hola":"mundo"}');

    final tampered = Uint8List.fromList(data)..[data.length - 1] ^= 1;
    expect(BackupCrypto.decrypt(tampered), isNull);
    expect(BackupCrypto.decrypt(Uint8List.fromList(utf8.encode('{"app":"focus"}'))), isNull);
  });
}
