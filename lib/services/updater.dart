import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';

import '../version.dart';

/// Una versión nueva publicada en GitHub Releases.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.assetName,
    required this.assetUrl,
    required this.size,
    required this.sha256,
  });

  final String version;
  final String notes;
  final String assetName;
  final String assetUrl;
  final int size;

  /// Huella SHA-256 que publica GitHub (puede faltar en releases antiguas).
  final String? sha256;
}

/// Busca, descarga y verifica actualizaciones desde github.com/emptystill/focus.
///
/// Solo se consulta la API pública de GitHub: no se envía ningún dato de la persona.
class Updater {
  static const repo = 'emptystill/focus';
  static const releasesUrl = 'https://github.com/$repo/releases/latest';
  static const _api = 'https://api.github.com/repos/$repo/releases/latest';

  /// ¿Es [a] una versión más nueva que [b]? ("0.10.0" > "0.9.3").
  static bool isNewer(String a, String b) {
    List<int> parse(String v) =>
        v.replaceFirst(RegExp('^v'), '').split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final x = parse(a), y = parse(b);
    for (var i = 0; i < 3; i++) {
      final xi = i < x.length ? x[i] : 0;
      final yi = i < y.length ? y[i] : 0;
      if (xi != yi) return xi > yi;
    }
    return false;
  }

  /// Nombre del archivo de esta plataforma en la release.
  static bool _isOurAsset(String name) {
    if (Platform.isAndroid) return name.startsWith('Focus-') && name.endsWith('.apk');
    if (Platform.isWindows) return name.startsWith('Focus-Setup-') && name.endsWith('.exe');
    return false;
  }

  /// Devuelve la versión nueva, o null si ya está al día. Lanza excepción si no hay conexión.
  static Future<UpdateInfo?> check() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(_api));
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'Focus-App');
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode == 404) return null; // aún no hay releases
      if (res.statusCode != 200) throw HttpException('GitHub respondió ${res.statusCode}');
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (data['draft'] == true || data['prerelease'] == true) return null;
      final version = (data['tag_name'] as String? ?? '').replaceFirst(RegExp('^v'), '');
      if (!isNewer(version, kAppVersion)) return null;
      for (final a in (data['assets'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>()) {
        final name = a['name'] as String? ?? '';
        if (!_isOurAsset(name)) continue;
        final digest = a['digest'] as String?;
        return UpdateInfo(
          version: version,
          notes: plainNotes(data['body'] as String? ?? ''),
          assetName: name,
          assetUrl: a['browser_download_url'] as String,
          size: (a['size'] as num?)?.toInt() ?? 0,
          sha256: digest != null && digest.startsWith('sha256:') ? digest.substring(7).toLowerCase() : null,
        );
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Descarga el archivo a la carpeta temporal y comprueba su huella.
  /// [onProgress] recibe un valor de 0 a 1 (o null si no se conoce el tamaño).
  static Future<File> download(UpdateInfo info, void Function(double? progress) onProgress) async {
    final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}focus-update');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}${info.assetName}');

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(info.assetUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'Focus-App');
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('La descarga falló (${res.statusCode})');
      final total = res.contentLength > 0 ? res.contentLength : info.size;
      final sink = file.openWrite();
      final digest = SHA256Digest();
      var received = 0;
      try {
        await for (final chunk in res) {
          final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
          digest.update(bytes, 0, bytes.length);
          sink.add(bytes);
          received += bytes.length;
          onProgress(total > 0 ? received / total : null);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received != total) throw const FileSystemException('La descarga quedó incompleta');
      final out = Uint8List(digest.digestSize);
      digest.doFinal(out, 0);
      final hex = out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      if (info.sha256 != null && hex != info.sha256) {
        file.deleteSync();
        throw const FileSystemException('El archivo descargado no coincide con el publicado');
      }
      return file;
    } finally {
      client.close(force: true);
    }
  }

  /// Quita el formato Markdown más común de las notas de la release.
  static String plainNotes(String md) {
    final lines = <String>[];
    for (var l in const LineSplitter().convert(md)) {
      if (l.trim().startsWith('## Descargas')) break; // la tabla de archivos no interesa aquí
      l = l.replaceAll(RegExp(r'^#+\s*'), '').replaceAll('**', '').replaceAll('`', '');
      l = l.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!);
      l = l.replaceFirst(RegExp(r'^\s*[-*]\s+'), '• ');
      lines.add(l);
    }
    return lines.join('\n').trim();
  }
}
