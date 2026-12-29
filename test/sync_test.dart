import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/services/sync_service.dart';

/// Almacén en memoria: cada "dispositivo" del test tiene el suyo.
class MapStore implements SyncStore {
  final m = <String, Object>{};
  @override
  String? getString(String key) => m[key] as String?;
  @override
  List<String>? getStringList(String key) => (m[key] as List?)?.cast<String>();
  @override
  Future<void> setString(String key, String value) async => m[key] = value;
  @override
  Future<void> setStringList(String key, List<String> value) async => m[key] = value;
  @override
  Future<void> remove(String key) async => m.remove(key);
}

String snapshot(DateTime created, String racha) =>
    jsonEncode({'app': 'focus', 'version': 1, 'created': created.toIso8601String(), 'prefs': {'racha': {'s': racha}}});

void main() {
  test('cifrado: ida y vuelta; rechaza otra clave o datos modificados', () {
    final k = SyncCrypto.newKey();
    final data = SyncCrypto.encrypt(k, '{"hola":"ñ"}');
    expect(SyncCrypto.decrypt(k, data), '{"hola":"ñ"}');
    expect(SyncCrypto.decrypt(SyncCrypto.newKey(), data), isNull);
    expect(SyncCrypto.decrypt(k, Uint8List.fromList(data)..[data.length - 1] ^= 1), isNull);
  });

  test('QR de emparejamiento', () {
    final k = SyncCrypto.newKey();
    final p = SyncPairing.decode(SyncPairing(k, 47820, ['192.168.1.20', '10.0.0.5']).encode())!;
    expect(p.key, k);
    expect(p.port, 47820);
    expect(p.hosts, ['192.168.1.20', '10.0.0.5']);
    expect(SyncPairing.decode('https://ejemplo.com'), isNull);
    expect(SyncPairing.decode('focus-sync:1:corto:1:x'), isNull);
  });

  test('el principal manda al PC y el otro teléfono lo recoge; nunca al revés', () async {
    final dir = await Directory.systemTemp.createTemp('focus_sync_test');
    addTearDown(() => dir.delete(recursive: true));

    final hubApplied = <String>[], recvApplied = <String>[];
    var senderState = snapshot(DateTime(2026, 12, 29, 10), '12 días');

    final hub = SyncService(MapStore(), export: () async => 'pc', apply: (j) async {
      hubApplied.add(j);
      return true;
    }, storeDir: dir, port: 0, discoveryPort: 0);
    addTearDown(hub.dispose);
    final code = SyncPairing.decode(await hub.hubPairingCode())!;
    // En el test el PC está en esta misma máquina
    final qr = SyncPairing(code.key, hub.boundPort!, ['127.0.0.1']).encode();

    final sender = SyncService(MapStore(), export: () async => senderState, apply: (_) async => fail('el principal no aplica nada'),
        discoveryPort: 1);
    addTearDown(sender.dispose);
    final receiver = SyncService(MapStore(), export: () async => 'infinix', apply: (j) async {
      recvApplied.add(j);
      return true;
    }, discoveryPort: 1);
    addTearDown(receiver.dispose);

    expect(await sender.pairWith(qr, SyncRole.sender), isTrue);
    expect(hubApplied, [senderState]);

    expect(await receiver.pairWith(qr, SyncRole.receiver), isTrue);
    expect(recvApplied, [senderState]);

    // Sin cambios: no se vuelve a aplicar
    expect(await sender.run(), isTrue);
    expect(await receiver.run(), isTrue);
    expect(hubApplied, hasLength(1));
    expect(recvApplied, hasLength(1));

    // Cambio en el principal: llega a los dos
    senderState = snapshot(DateTime(2026, 12, 29, 11), '13 días');
    expect(await sender.run(), isTrue);
    expect(await receiver.run(), isTrue);
    expect(hubApplied.last, senderState);
    expect(recvApplied.last, senderState);

    // Un progreso más antiguo no reemplaza al nuevo
    senderState = snapshot(DateTime(2026, 12, 28), 'viejo');
    expect(await sender.run(), isTrue);
    expect(await receiver.run(), isTrue);
    expect(hubApplied.last, isNot(senderState));
    expect(recvApplied.last, isNot(senderState));
  });

  test('el PC rechaza lo que no viene cifrado con su clave', () async {
    final dir = await Directory.systemTemp.createTemp('focus_sync_test');
    addTearDown(() => dir.delete(recursive: true));
    var applied = 0;
    final hub = SyncService(MapStore(), export: () async => 'pc', apply: (_) async {
      applied++;
      return true;
    }, storeDir: dir, port: 0, discoveryPort: 0);
    addTearDown(hub.dispose);
    await hub.hubPairingCode();
    final intruder = SyncService(MapStore(), export: () async => snapshot(DateTime(2027), 'x'), apply: (_) async => true,
        discoveryPort: 1);
    addTearDown(intruder.dispose);
    final qr = SyncPairing(SyncCrypto.newKey(), hub.boundPort!, ['127.0.0.1']).encode();
    expect(await intruder.pairWith(qr, SyncRole.sender), isFalse);
    expect(applied, 0);
  });
}
