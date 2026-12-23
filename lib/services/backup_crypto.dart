import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Cifrado de las copias .focus, idéntico al de Android (Backup.kt):
/// "FOCUSBK1" + IV (12 bytes) + AES-256-GCM(texto) con etiqueta de 16 bytes.
/// Así una copia hecha en el teléfono se restaura en Windows y al revés.
class BackupCrypto {
  static final Uint8List _magic = Uint8List.fromList(ascii.encode('FOCUSBK1'));
  static const _ivLen = 12;

  static Uint8List _key() =>
      SHA256Digest().process(Uint8List.fromList(utf8.encode('focus-app/backup/v1/7f3c9a1e-mantente-firme')));

  static GCMBlockCipher _cipher(bool encrypt, Uint8List iv) =>
      GCMBlockCipher(AESEngine())..init(encrypt, AEADParameters(KeyParameter(_key()), 128, iv, Uint8List(0)));

  static Uint8List encrypt(String plain) {
    final rnd = Random.secure();
    final iv = Uint8List.fromList(List.generate(_ivLen, (_) => rnd.nextInt(256)));
    final body = _cipher(true, iv).process(Uint8List.fromList(utf8.encode(plain)));
    return Uint8List.fromList([..._magic, ...iv, ...body]);
  }

  /// null si no es una copia de Focus o fue modificada.
  static String? decrypt(Uint8List data) {
    if (data.length <= _magic.length + _ivLen) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (data[i] != _magic[i]) return null;
    }
    try {
      final iv = data.sublist(_magic.length, _magic.length + _ivLen);
      final plain = _cipher(false, iv).process(data.sublist(_magic.length + _ivLen));
      return utf8.decode(plain);
    } catch (_) {
      return null;
    }
  }
}
