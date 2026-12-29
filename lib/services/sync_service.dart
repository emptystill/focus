import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Papel de este dispositivo en la sincronización por Wi‑Fi.
/// - hub: el PC. Siempre encendido en la bandeja: recibe el progreso del teléfono
///   principal, lo aplica y lo guarda para los demás.
/// - sender: el teléfono principal (Pixel 7). Manda su progreso al PC.
/// - receiver: otro teléfono (Infinix). Recoge del PC el progreso del principal.
enum SyncRole { none, hub, sender, receiver }

/// Cifrado de lo que viaja por la red: AES‑256‑GCM con la clave del emparejamiento.
/// "FOCUSSY1" + IV (12 bytes) + texto cifrado con etiqueta de 16 bytes.
class SyncCrypto {
  static final Uint8List _magic = Uint8List.fromList(ascii.encode('FOCUSSY1'));
  static const _ivLen = 12;

  static GCMBlockCipher _cipher(bool encrypt, Uint8List key, Uint8List iv) =>
      GCMBlockCipher(AESEngine())..init(encrypt, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));

  static Uint8List encrypt(Uint8List key, String plain) {
    final rnd = Random.secure();
    final iv = Uint8List.fromList(List.generate(_ivLen, (_) => rnd.nextInt(256)));
    final body = _cipher(true, key, iv).process(Uint8List.fromList(utf8.encode(plain)));
    return Uint8List.fromList([..._magic, ...iv, ...body]);
  }

  /// null si no viene de un dispositivo emparejado o fue modificado.
  static String? decrypt(Uint8List key, Uint8List data) {
    if (data.length <= _magic.length + _ivLen) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (data[i] != _magic[i]) return null;
    }
    try {
      final iv = data.sublist(_magic.length, _magic.length + _ivLen);
      return utf8.decode(_cipher(false, key, iv).process(data.sublist(_magic.length + _ivLen)));
    } catch (_) {
      return null;
    }
  }

  static Uint8List newKey() {
    final rnd = Random.secure();
    return Uint8List.fromList(List.generate(32, (_) => rnd.nextInt(256)));
  }

  /// Identificador corto de la clave (para que el PC solo responda a sus teléfonos).
  static String keyId(Uint8List key) =>
      SHA256Digest().process(key).sublist(0, 6).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Dónde guarda la sincronización sus datos (SharedPreferences en la app; un mapa en los tests).
abstract class SyncStore {
  String? getString(String key);
  List<String>? getStringList(String key);
  Future<void> setString(String key, String value);
  Future<void> setStringList(String key, List<String> value);
  Future<void> remove(String key);
}

class PrefsSyncStore implements SyncStore {
  PrefsSyncStore(this._p);
  final SharedPreferences _p;
  @override
  String? getString(String key) => _p.getString(key);
  @override
  List<String>? getStringList(String key) => _p.getStringList(key);
  @override
  Future<void> setString(String key, String value) => _p.setString(key, value);
  @override
  Future<void> setStringList(String key, List<String> value) => _p.setStringList(key, value);
  @override
  Future<void> remove(String key) => _p.remove(key);
}

/// Datos del QR de emparejamiento que muestra el PC.
class SyncPairing {
  const SyncPairing(this.key, this.port, this.hosts);

  final Uint8List key;
  final int port;
  final List<String> hosts;

  static const _prefix = 'focus-sync:1:';

  String encode() => '$_prefix${base64Url.encode(key)}:$port:${hosts.join(',')}';

  static SyncPairing? decode(String text) {
    if (!text.startsWith(_prefix)) return null;
    final parts = text.substring(_prefix.length).split(':');
    if (parts.length != 3) return null;
    try {
      final key = Uint8List.fromList(base64Url.decode(parts[0]));
      final port = int.parse(parts[1]);
      if (key.length != 32 || port <= 0 || port > 65535) return null;
      return SyncPairing(key, port, parts[2].split(',').where((h) => h.isNotEmpty).toList());
    } catch (_) {
      return null;
    }
  }
}

/// Sincroniza el progreso de Focus entre dispositivos de la misma red Wi‑Fi,
/// sin servidores ni cuentas. Va en una sola dirección: el teléfono principal
/// manda; el PC y los demás teléfonos lo copian.
///
/// Lo que llega se aplica como una copia de seguridad: nunca baja la protección
/// (palabras, dominios y apps solo se suman) y la espera para desactivar no viaja.
class SyncService extends ChangeNotifier {
  SyncService(
    this._prefs, {
    required this.export,
    required this.apply,
    this.storeDir,
    this.port = defaultPort,
    this.discoveryPort = defaultDiscoveryPort,
  });

  final SyncStore _prefs;

  /// Progreso de este dispositivo (la copia de seguridad en JSON).
  final Future<String> Function() export;

  /// Aplica el progreso recibido. Devuelve false si no era válido.
  final Future<bool> Function(String json) apply;

  /// Dónde guarda el PC el último progreso recibido (para pasarlo a los demás teléfonos).
  final Directory? storeDir;

  final int port;
  final int discoveryPort;

  static const defaultPort = 47820;
  static const defaultDiscoveryPort = 47821;
  static const _path = '/focus-sync/v1';
  static const every = Duration(minutes: 5);

  static const kRole = 'sync_role';
  static const kKey = 'sync_key';
  static const kHosts = 'sync_hosts';
  static const kLast = 'sync_last';
  static const kContact = 'sync_contact';
  static const kSentHash = 'sync_sent_hash';
  static const kRutinaHash = 'sync_rutina_hash';

  /// Claves propias de este dispositivo: ni viajan ni se sobrescriben al sincronizar.
  static bool isLocalKey(String k) => k.startsWith('sync_');

  HttpServer? _server;
  RawDatagramSocket? _udp;
  Timer? _timer;
  bool _busy = false;

  /// Último error (para mostrarlo en Ajustes), o null si fue bien.
  String? lastError;

  SyncRole get role => SyncRole.values.firstWhere((r) => r.name == _prefs.getString(kRole), orElse: () => SyncRole.none);

  Uint8List? get _key {
    final k = _prefs.getString(kKey);
    return k == null ? null : Uint8List.fromList(base64.decode(k));
  }

  bool get paired => role != SyncRole.none && _key != null;

  /// Puerto en el que escucha el PC (null si no está escuchando).
  int? get boundPort => _server?.port;
  bool get busy => _busy;

  /// Cuándo habló por última vez con otro dispositivo.
  DateTime? get lastContact => DateTime.tryParse(_prefs.getString(kContact) ?? '');

  /// Fecha del último progreso del teléfono principal que tiene este dispositivo.
  DateTime? get lastSnapshot => DateTime.tryParse(_prefs.getString(kLast) ?? '');

  /// Arranca según el papel guardado (al abrir Focus).
  Future<void> start({bool runNow = true}) async {
    if (!paired) return;
    if (role == SyncRole.hub) {
      await _startHub();
    } else {
      _timer?.cancel();
      _timer = Timer.periodic(every, (_) => run());
      if (runNow) unawaited(run());
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _server?.close(force: true);
    _server = null;
    _udp?.close();
    _udp = null;
  }

  /// Deja de sincronizar y olvida el emparejamiento.
  Future<void> unpair() async {
    await stop();
    for (final k in [kRole, kKey, kHosts, kLast, kContact, kSentHash, kRutinaHash]) {
      await _prefs.remove(k);
    }
    await _snapshotFile?.delete().catchError((_) => File(''));
    lastError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }

  // ---------------- PC (hub) ----------------

  /// Prepara el PC para emparejar y devuelve el contenido del QR.
  Future<String> hubPairingCode() async {
    if (_key == null || role != SyncRole.hub) {
      await _prefs.setString(kKey, base64.encode(SyncCrypto.newKey()));
      await _prefs.setString(kRole, SyncRole.hub.name);
    }
    await _startHub();
    final hosts = <String>[];
    try {
      for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in ni.addresses) {
          if (!a.isLoopback && !a.isLinkLocal) hosts.add(a.address);
        }
      }
    } catch (_) {}
    notifyListeners();
    return SyncPairing(_key!, _server?.port ?? port, hosts).encode();
  }

  File? get _snapshotFile => storeDir == null ? null : File('${storeDir!.path}${Platform.pathSeparator}sync_snapshot.bin');

  Future<void> _startHub() async {
    if (_server != null) return;
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
      _server!.listen(_handle, onError: (_) {});
    } catch (e) {
      lastError = 'No se pudo abrir la sincronización en este PC.';
      notifyListeners();
      return;
    }
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, discoveryPort, reuseAddress: true);
      _udp!.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = _udp?.receive();
        final key = _key;
        if (dg == null || key == null) return;
        if (utf8.decode(dg.data, allowMalformed: true) == 'FOCUSSYNC1?${SyncCrypto.keyId(key)}') {
          _udp?.send(utf8.encode('FOCUSSYNC1!${SyncCrypto.keyId(key)}:${_server?.port ?? port}'), dg.address, dg.port);
        }
      });
    } catch (_) {
      // Sin descubrimiento: los teléfonos siguen usando la dirección del QR.
    }
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final key = _key;
      if (key == null) {
        res.statusCode = HttpStatus.forbidden;
      } else if (req.method == 'POST' && req.uri.path == '$_path/push') {
        final body = await _readBody(req);
        final plain = body == null ? null : SyncCrypto.decrypt(key, body);
        final created = plain == null ? null : _created(plain);
        if (plain == null || created == null) {
          res.statusCode = HttpStatus.forbidden;
        } else if (!_isNewer(created)) {
          res.statusCode = HttpStatus.alreadyReported;
        } else if (await apply(plain)) {
          await _snapshotFile?.parent.create(recursive: true);
          await _snapshotFile?.writeAsBytes(body!, flush: true);
          await _prefs.setString(kLast, created.toIso8601String());
          await _touch();
          res.statusCode = HttpStatus.ok;
        } else {
          res.statusCode = HttpStatus.badRequest;
        }
      } else if (req.method == 'GET' && req.uri.path == '$_path/latest') {
        final after = DateTime.tryParse(req.uri.queryParameters['after'] ?? '');
        final last = lastSnapshot;
        final file = _snapshotFile;
        if (last != null && file != null && (after == null || last.isAfter(after)) && await file.exists()) {
          res.statusCode = HttpStatus.ok;
          res.add(await file.readAsBytes());
        } else {
          res.statusCode = HttpStatus.noContent;
        }
        await _touch();
      } else {
        res.statusCode = HttpStatus.notFound;
      }
    } catch (_) {
      res.statusCode = HttpStatus.internalServerError;
    }
    await res.close();
  }

  static Future<Uint8List?> _readBody(Stream<List<int>> s) async {
    const max = 64 * 1024 * 1024;
    final b = BytesBuilder(copy: false);
    await for (final chunk in s) {
      b.add(chunk);
      if (b.length > max) return null;
    }
    return b.takeBytes();
  }

  // ---------------- Teléfonos ----------------

  /// Empareja este teléfono con el PC (QR escaneado) y prueba la conexión.
  Future<bool> pairWith(String qr, SyncRole asRole) async {
    final p = SyncPairing.decode(qr);
    if (p == null || asRole == SyncRole.hub || asRole == SyncRole.none) return false;
    await _prefs.setString(kKey, base64.encode(p.key));
    await _prefs.setString(kRole, asRole.name);
    await _prefs.setStringList(kHosts, [for (final h in p.hosts) '$h:${p.port}']);
    await _prefs.remove(kLast);
    await _prefs.remove(kSentHash);
    await start(runNow: false);
    return run();
  }

  /// Una ronda: el principal manda su progreso; los demás recogen el último.
  /// Devuelve true si pudo hablar con el PC.
  Future<bool> run() async {
    if (_busy || !paired || role == SyncRole.hub) return false;
    _busy = true;
    notifyListeners();
    try {
      final ok = role == SyncRole.sender ? await _push() : await _pull();
      lastError = ok ? null : 'No se encontró el PC. ¿Están en el mismo Wi‑Fi y Focus abierto en el PC?';
      return ok;
    } catch (_) {
      lastError = 'No se pudo sincronizar.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> _push() async {
    final key = _key!;
    final json = await export();
    final hash = _hashWithoutDate(json);
    // Sin cambios desde lo último que el PC confirmó: no hace falta mandar nada.
    if (hash == _prefs.getString(kSentHash)) return _reach((host) => _get(host, '$_path/latest?after=9999-01-01').then((r) => r != null));
    final body = SyncCrypto.encrypt(key, json);
    final ok = await _reach((host) async {
      final status = await _post(host, '$_path/push', body);
      return status == HttpStatus.ok || status == HttpStatus.alreadyReported;
    });
    if (ok) await _prefs.setString(kSentHash, hash);
    return ok;
  }

  Future<bool> _pull() async {
    final key = _key!;
    Uint8List? got;
    final after = lastSnapshot?.toIso8601String() ?? '';
    final ok = await _reach((host) async {
      final r = await _get(host, '$_path/latest?after=${Uri.encodeQueryComponent(after)}');
      if (r == null) return false;
      got = r.isEmpty ? null : r;
      return true;
    });
    if (got != null) {
      final plain = SyncCrypto.decrypt(key, got!);
      final created = plain == null ? null : _created(plain);
      if (plain != null && created != null && _isNewer(created) && await apply(plain)) {
        await _prefs.setString(kLast, created.toIso8601String());
      }
    }
    return ok;
  }

  /// Prueba las direcciones conocidas del PC y, si ninguna responde, lo busca en la red.
  Future<bool> _reach(Future<bool> Function(String host) attempt) async {
    final known = _prefs.getStringList(kHosts) ?? const [];
    for (final h in known) {
      if (await attempt(h)) {
        await _remember(h);
        return true;
      }
    }
    for (final h in await _discover()) {
      if (known.contains(h)) continue;
      if (await attempt(h)) {
        await _remember(h);
        return true;
      }
    }
    return false;
  }

  Future<void> _remember(String host) async {
    final hosts = [host, ...(_prefs.getStringList(kHosts) ?? const <String>[]).where((h) => h != host)].take(6).toList();
    await _prefs.setStringList(kHosts, hosts);
    await _touch();
  }

  Future<List<String>> _discover() async {
    final key = _key;
    if (key == null) return const [];
    final found = <String>{};
    RawDatagramSocket? s;
    try {
      s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      final id = SyncCrypto.keyId(key);
      s.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = s?.receive();
        if (dg == null) return;
        final msg = utf8.decode(dg.data, allowMalformed: true);
        final prefix = 'FOCUSSYNC1!$id:';
        if (msg.startsWith(prefix)) {
          final p = int.tryParse(msg.substring(prefix.length));
          if (p != null) found.add('${dg.address.address}:$p');
        }
      });
      s.send(utf8.encode('FOCUSSYNC1?$id'), InternetAddress('255.255.255.255'), discoveryPort);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    } catch (_) {
    } finally {
      s?.close();
    }
    return found.toList();
  }

  HttpClient _client() => HttpClient()..connectionTimeout = const Duration(seconds: 3);

  Future<int?> _post(String host, String path, Uint8List body) async {
    final c = _client();
    try {
      final req = await c.postUrl(Uri.parse('http://$host$path'));
      req.headers.contentType = ContentType.binary;
      req.contentLength = body.length;
      req.add(body);
      final res = await req.close().timeout(const Duration(seconds: 60));
      await res.drain<void>();
      return res.statusCode;
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  /// Cuerpo de la respuesta (vacío si no hay nada nuevo), o null si no respondió.
  Future<Uint8List?> _get(String host, String path) async {
    final c = _client();
    try {
      final req = await c.getUrl(Uri.parse('http://$host$path'));
      final res = await req.close().timeout(const Duration(seconds: 60));
      final body = await _readBody(res);
      if (res.statusCode == HttpStatus.noContent) return Uint8List(0);
      if (res.statusCode != HttpStatus.ok) return null;
      return body;
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  // ---------------- Utilidades ----------------

  Future<void> _touch() async {
    await _prefs.setString(kContact, DateTime.now().toIso8601String());
    notifyListeners();
  }

  bool _isNewer(DateTime created) {
    final last = lastSnapshot;
    return last == null || created.isAfter(last);
  }

  static DateTime? _created(String json) {
    try {
      return DateTime.tryParse((jsonDecode(json) as Map<String, dynamic>)['created'] as String? ?? '');
    } catch (_) {
      return null;
    }
  }

  static String hashOf(String s) => base64.encode(SHA256Digest().process(Uint8List.fromList(utf8.encode(s))));

  static String _hashWithoutDate(String json) {
    var s = json;
    try {
      final m = jsonDecode(json) as Map<String, dynamic>..remove('created');
      s = jsonEncode(m);
    } catch (_) {}
    return base64.encode(SHA256Digest().process(Uint8List.fromList(utf8.encode(s))));
  }
}
