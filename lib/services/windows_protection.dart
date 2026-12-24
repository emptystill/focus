import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'desktop_shell.dart';
import 'guard_alerts.dart';

/// Estado de Focus Guard en Windows (lo escribe el guardián en status.json).
class WindowsGuardStatus {
  const WindowsGuardStatus({
    required this.installed,
    required this.active,
    required this.fresh,
    required this.wantsOn,
    required this.disabling,
    this.errors = const [],
    this.outdated = false,
    this.version = 0,
    this.focusId,
    this.writable = true,
    this.tamper = const [],
    this.lastRun,
  });

  /// Lo que el guardián tuvo que reparar porque alguien lo cambió (v7).
  final List<GuardTamper> tamper;

  /// Última vez que se ejecutó el guardián.
  final DateTime? lastRun;

  /// La app puede escribir sus órdenes al guardián (user\settings.json).
  /// Versiones anteriores del instalador quitaban este permiso sin querer.
  final bool writable;

  /// Versión del guardián instalado (el modo concentración necesita la 4).
  final int version;

  /// Sesión de concentración que el guardián está aplicando.
  final String? focusId;

  /// El guardián instalado es más antiguo que el que trae esta versión de Focus.
  final bool outdated;

  /// El guardián está instalado (tarea del sistema + script).
  final bool installed;

  /// El guardián dice que la protección está aplicada.
  final bool active;

  /// El guardián se ejecutó hace poco (si no, alguien lo detuvo o borró).
  final bool fresh;

  /// La app pidió tener la protección encendida.
  final bool wantsOn;

  /// La app confirmó la desactivación y el guardián aún no la aplicó.
  final bool disabling;

  final List<String> errors;
}

/// Protección en Windows. La hace Focus Guard: una tarea del sistema (SYSTEM)
/// que ejecuta assets/windows/guard.ps1 cada minuto. La app, sin permisos de
/// administrador, solo escribe user\settings.json; el guardián decide.
class WindowsProtection {
  static const _freshFor = Duration(minutes: 4);

  String get _base => '${Platform.environment['ProgramData'] ?? r'C:\ProgramData'}\\FocusApp';
  File get _settingsFile => File('$_base\\user\\settings.json');
  File get _statusFile => File('$_base\\status.json');
  bool get _installed => File('$_base\\guard.ps1').existsSync();

  /// Carpeta de los scripts dentro de la app instalada.
  String get _scriptsDir =>
      '${File(Platform.resolvedExecutable).parent.path}\\data\\flutter_assets\\assets\\windows';

  Future<Map<String, dynamic>> _read(File f) async {
    try {
      if (await f.exists()) {
        var text = await f.readAsString();
        if (text.startsWith('\uFEFF')) text = text.substring(1);
        final v = jsonDecode(text);
        if (v is Map<String, dynamic>) return v;
      }
    } catch (_) {}
    return {};
  }

  Future<bool> _updateSettings(void Function(Map<String, dynamic> s) change) async {
    try {
      final s = await _read(_settingsFile);
      change(s);
      await _settingsFile.writeAsString(jsonEncode(s));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<WindowsGuardStatus> status() async {
    final installed = _installed;
    final st = await _read(_statusFile);
    final settings = await _read(_settingsFile);
    final last = DateTime.tryParse(st['lastRun'] as String? ?? '');
    final fresh = last != null && DateTime.now().toUtc().difference(last.toUtc()) < _freshFor;
    final writable = !installed || _canWriteSettings();
    return WindowsGuardStatus(
      installed: installed,
      active: installed && fresh && st['active'] == true,
      fresh: fresh,
      wantsOn: settings['enabled'] == true,
      disabling: settings['confirmDisable'] == true,
      errors: [for (final e in (st['errors'] as List<dynamic>? ?? const [])) e.toString()],
      outdated: installed && fresh && (((st['version'] as num?)?.toInt() ?? 0) < _bundledVersion() || !writable),
      writable: writable,
      version: installed ? ((st['version'] as num?)?.toInt() ?? 0) : 0,
      focusId: st['focusId'] as String?,
      tamper: GuardTamper.parse(st['tamper']),
      lastRun: last,
    );
  }

  int? _bundled;

  /// Abre los ajustes para escribir sin cambiarlos (modo "añadir").
  bool _canWriteSettings() {
    try {
      final f = _settingsFile;
      if (!f.existsSync()) return Directory(f.parent.path).existsSync();
      f.openSync(mode: FileMode.append).closeSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Versión del guardián que trae la app ("$Version = N" en guard.ps1).
  int _bundledVersion() {
    if (_bundled != null) return _bundled!;
    try {
      final text = File('$_scriptsDir\\guard.ps1').readAsStringSync();
      final m = RegExp(r'^\$Version = (\d+)', multiLine: true).firstMatch(text);
      _bundled = int.parse(m!.group(1)!);
    } catch (_) {
      _bundled = 0;
    }
    return _bundled!;
  }

  /// Instala la versión nueva del guardián (pide permiso de administrador).
  /// No apaga nada: la protección y la espera siguen igual.
  Future<bool> update() => _runElevated('install.ps1');

  /// Enciende la protección. La primera vez (o si alguien quitó el guardián)
  /// lo instala: Windows pide permiso de administrador.
  Future<bool> enable() async {
    final s = await status();
    if (!s.installed || !s.fresh) return _runElevated('install.ps1');
    return _updateSettings((m) {
      m['enabled'] = true;
      m.remove('disableRequest');
      m['confirmDisable'] = false;
    });
  }

  /// Sesión de concentración para el guardián (null = ninguna). Ver guard.ps1.
  Future<bool> setFocusSession(Map<String, dynamic>? session) => _updateSettings((m) {
        if (session == null) {
          m.remove('focus');
        } else {
          m['focus'] = session;
        }
      });

  /// Marca (o quita) la petición de desactivar. El guardián mide la espera.
  Future<void> setDisableRequest(DateTime? at) => _updateSettings((m) {
        if (at != null) {
          m['disableRequest'] = at.toUtc().toIso8601String();
        } else if (m['confirmDisable'] != true) {
          // Si ya se confirmó, la petición se mantiene hasta que el guardián la aplique.
          m.remove('disableRequest');
        }
      });

  /// Confirma la desactivación (tras la espera). El guardián la aplica en ≤1 min.
  Future<void> confirmDisable() => _updateSettings((m) => m['confirmDisable'] = true);

  Future<void> setCustomDomains(List<String> domains) => _updateSettings((m) => m['customDomains'] = domains);

  /// Apps bloqueadas: nombre del .exe -> 'always' | 'night'. Focus Guard las cierra.
  Future<void> setBlockedApps(Map<String, String> apps, int nightStart, int nightEnd) => _updateSettings((m) {
        m['blockedApps'] = apps;
        m['nightStart'] = nightStart;
        m['nightEnd'] = nightEnd;
      });

  /// Programas que se pueden bloquear: accesos del menú Inicio y ventanas abiertas,
  /// sin los de Windows. Devuelve [(nombre.exe, nombre visible)].
  Future<List<(String, String)>> installedPrograms() async {
    const script = r'''
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$win = $env:windir.ToLower()
$items = @()
$sh = New-Object -ComObject WScript.Shell
$dirs = @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs")
foreach ($f in Get-ChildItem -LiteralPath $dirs -Recurse -Filter *.lnk -ErrorAction SilentlyContinue) {
  try {
    $t = $sh.CreateShortcut($f.FullName).TargetPath
    if ($t -and $t.ToLower().EndsWith('.exe') -and -not $t.ToLower().StartsWith($win)) {
      $items += [pscustomobject]@{ exe = [IO.Path]::GetFileName($t).ToLower(); label = $f.BaseName }
    }
  } catch {}
}
foreach ($p in Get-Process | Where-Object { $_.MainWindowHandle -ne 0 -and $_.Path }) {
  if ($p.Path.ToLower().StartsWith($win)) { continue }
  $label = $p.MainModule.FileVersionInfo.FileDescription
  if (-not $label) { $label = $p.ProcessName }
  $items += [pscustomobject]@{ exe = "$($p.ProcessName.ToLower()).exe"; label = $label }
}
@($items | Sort-Object exe -Unique) | ConvertTo-Json -Compress
''';
    try {
      final r = await Process.run(
        'powershell.exe',
        ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', _encode(script)],
        stdoutEncoding: utf8,
      );
      final out = (r.stdout as String).trim();
      if (out.isEmpty) return [];
      final decoded = jsonDecode(out);
      final list = decoded is List ? decoded : [decoded];
      final result = <(String, String)>[
        for (final e in list.cast<Map<String, dynamic>>())
          if (e['exe'] is String && e['exe'] != 'focus_app.exe') (e['exe'] as String, (e['label'] ?? e['exe']).toString()),
      ];
      result.sort((a, b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase()));
      return result;
    } catch (_) {
      return [];
    }
  }

  /// Quita Focus Guard del sistema (solo si la protección ya está apagada).
  Future<bool> uninstall() => _runElevated('uninstall.ps1');

  /// Ejecuta un script de assets/windows como administrador (con aviso de Windows).
  Future<bool> _runElevated(String script) async {
    final dir = _scriptsDir;
    final file = '$dir\\$script';
    if (!File(file).existsSync()) return false;
    String q(String s) => "'${s.replaceAll("'", "''")}'";
    final command = '\$p = Start-Process -FilePath powershell.exe -Verb RunAs -Wait -PassThru -WindowStyle Hidden '
        "-ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',${q('"$file"')},'-Source',${q('"$dir"')}); "
        'exit \$p.ExitCode';
    try {
      // El aviso de administrador de Windows quita el foco: Focus no debe esconderse.
      final r = await DesktopShell.instance.keepOpen(
        () => Process.run('powershell.exe', [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-EncodedCommand',
          _encode(command),
        ]),
      );
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// PowerShell -EncodedCommand: UTF-16LE en base64 (evita problemas de comillas).
  static String _encode(String command) {
    final units = command.codeUnits;
    final bytes = ByteData(units.length * 2);
    for (var i = 0; i < units.length; i++) {
      bytes.setUint16(i * 2, units[i], Endian.little);
    }
    return base64.encode(bytes.buffer.asUint8List());
  }

  /// Abre un enlace (WhatsApp Web, tel:) con el programa predeterminado.
  static Future<bool> openUrl(String url) async {
    try {
      final r = await Process.run('rundll32.exe', ['url.dll,FileProtocolHandler', url]);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
