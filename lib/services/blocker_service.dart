import 'dart:convert';
import 'dart:io' show File, Platform, Process, exit;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'backup_crypto.dart';
import 'desktop_shell.dart';
import 'guard_alerts.dart';
import 'windows_notifier.dart';
import 'windows_protection.dart';

export 'windows_notifier.dart' show FocusNotice;

enum ProtectionState { unknown, active, inactive, unsupported }

class BlockerStatus {
  const BlockerStatus({
    required this.state,
    this.blockedCount = 0,
    this.enabled = false,
    this.revokedAt,
    this.guardEnabled = false,
    this.disabling = false,
    this.issues = const [],
    this.guardOutdated = false,
    this.guardInstalled = false,
    this.guardLastRun,
    this.tamper = const [],
    this.batteryOk = true,
    this.vpnRestarts = 0,
    this.maker = '',
  });

  /// Android: el ahorro de batería no se aplica a Focus.
  final bool batteryOk;

  /// Android: veces que Focus volvió a encender la VPN porque el teléfono la cerró.
  final int vpnRestarts;

  /// Android: fabricante (p. ej. 'infinix').
  final String maker;

  /// Fabricantes que suelen cerrar las apps en segundo plano aunque tengan una VPN.
  bool get aggressiveMaker => const {
        'infinix', 'tecno', 'itel', 'xiaomi', 'redmi', 'poco', 'oppo', 'realme', 'oneplus', 'vivo', 'huawei', 'honor',
      }.contains(maker);

  /// Windows: Focus Guard está instalado.
  final bool guardInstalled;

  /// Windows: última ejecución de Focus Guard.
  final DateTime? guardLastRun;

  /// Windows: lo que Focus Guard reparó porque alguien lo cambió.
  final List<GuardTamper> tamper;

  /// Windows: hay una versión nueva de Focus Guard para instalar.
  final bool guardOutdated;

  /// Windows: la desactivación está confirmada y Focus Guard la aplicará en ≤1 min.
  final bool disabling;

  /// Windows: reglas que Focus Guard no pudo aplicar.
  final List<String> issues;

  /// El escudo avanzado (servicio de accesibilidad) está activado.
  final bool guardEnabled;

  final ProtectionState state;

  /// Número total de consultas bloqueadas.
  final int blockedCount;

  /// La protección debería estar encendida (el usuario no la apagó desde la app).
  final bool enabled;

  /// Momento en que se apagó desde fuera de la app (Ajustes de Android).
  final DateTime? revokedAt;

  bool get isActive => state == ProtectionState.active;
  bool get isSupported => state != ProtectionState.unsupported;

  /// Se apagó sin pasar por la espera obligatoria.
  bool get interrupted => state == ProtectionState.inactive && enabled;

  static const unknown = BlockerStatus(state: ProtectionState.unknown);
  static const unsupported = BlockerStatus(state: ProtectionState.unsupported);
}

/// Puente con el código nativo que hace el bloqueo real.
/// Android: VPN DNS local (ver BlockerVpnService.kt).
/// Windows: Focus Guard, tarea del sistema con DNS filtrado (ver windows_protection.dart).
class BlockerService {
  static const MethodChannel _channel = MethodChannel('focus_app/blocker');

  final WindowsProtection _win = WindowsProtection();
  late final WindowsNotifier _notifier = WindowsNotifier();

  /// Funciones nativas de Android (VPN, escudo, widget, notificaciones…).
  bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// En `flutter test` no se toca el sistema real (guardián, notificaciones…).
  static final bool _underTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  bool get isWindows => !kIsWeb && Platform.isWindows && !_underTest;

  /// Hay bloqueo real en esta plataforma.
  bool get canProtect => isSupported || isWindows;

  WindowsProtection get windows => _win;

  /// Bloqueo de la app con huella / Windows Hello.
  bool get canLock => isSupported || isWindows;

  /// Recordatorios con notificaciones del sistema.
  bool get canRemind => isSupported || isWindows;

  /// Bloqueo de apps (Android: escudo de accesibilidad; Windows: Focus Guard).
  bool get canBlockApps => isSupported || isWindows;

  Future<bool> start() async {
    if (isWindows) return _win.enable();
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('startProtection') ?? false;
    } on Exception {
      return false;
    }
  }

  /// Apaga la protección (solo tras la espera). En Windows lo aplica Focus Guard.
  Future<void> stop() async {
    if (isWindows) return _win.confirmDisable();
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stopProtection');
    } on Exception {
      // ignorado
    }
  }

  Future<BlockerStatus> status() async {
    if (isWindows) {
      final s = await _win.status();
      return BlockerStatus(
        state: s.active ? ProtectionState.active : ProtectionState.inactive,
        // Si el guardián debería estar encendido pero no responde, alguien lo detuvo.
        enabled: s.wantsOn && !s.disabling,
        disabling: s.disabling,
        issues: s.errors,
        guardOutdated: s.outdated,
        guardInstalled: s.installed,
        guardLastRun: s.lastRun,
        tamper: s.tamper,
      );
    }
    if (!isSupported) return BlockerStatus.unsupported;
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('getStatus');
      if (m == null) return BlockerStatus.unknown;
      final revoked = (m['revokedAt'] as num?)?.toInt() ?? 0;
      final active = m['active'] as bool? ?? false;
      return BlockerStatus(
        state: active ? ProtectionState.active : ProtectionState.inactive,
        blockedCount: (m['blockedCount'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? false,
        revokedAt: revoked > 0 ? DateTime.fromMillisecondsSinceEpoch(revoked) : null,
        guardEnabled: m['guardEnabled'] as bool? ?? false,
        batteryOk: m['batteryOk'] as bool? ?? true,
        vpnRestarts: (m['restarts'] as num?)?.toInt() ?? 0,
        maker: m['maker'] as String? ?? '',
      );
    } on Exception {
      return BlockerStatus.unknown;
    }
  }

  Future<void> setCustomDomains(List<String> domains) async {
    if (isWindows) return _win.setCustomDomains(domains);
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('setCustomDomains', {'domains': domains});
    } on Exception {
      // ignorado
    }
  }

  /// Windows: el guardián mide la espera desde que ve la petición.
  // ---------- Modo concentración ----------

  /// Devuelve false si no se pudo pasar la sesión al guardián (Windows) o a
  /// FocusMode.kt (Android).
  Future<bool> setFocusSession(Map<String, dynamic>? session) async {
    if (isWindows) return _win.setFocusSession(session);
    if (!isSupported) return true;
    final ok = await _safe(
      () => _channel.invokeMethod<bool>('setFocusSession', {'json': session == null ? null : jsonEncode(session)}),
    );
    return ok ?? false;
  }

  // ---------- Pasos (Android) ----------

  /// {available, permitted, days (JSON fecha -> pasos)} tras leer el contador.
  Future<Map<dynamic, dynamic>?> getSteps() async {
    if (!isSupported || isWindows) return null;
    return _safe(() => _channel.invokeMethod<Map<dynamic, dynamic>>('getSteps'));
  }

  /// Restaurar una copia: pasos por día y registro de mañanas (se combinan con lo actual).
  Future<void> importNativeBackup({String? steps, String? sleepLog}) async {
    if (!isSupported || isWindows) return;
    await _safe(() => _channel.invokeMethod<bool>('importNativeBackup', {'steps': steps, 'sleepLog': sleepLog}));
  }

  Future<bool> requestStepsPermission() async {
    if (!isSupported || isWindows) return false;
    return await _safe(() => _channel.invokeMethod<bool>('requestStepsPermission')) ?? false;
  }

  Future<bool> startLiveSteps() async {
    if (!isSupported || isWindows) return false;
    return await _safe(() => _channel.invokeMethod<bool>('startLiveSteps')) ?? false;
  }

  Future<int> liveSteps() async => await _safe(() => _channel.invokeMethod<int>('liveSteps')) ?? 0;

  Future<void> stopLiveSteps() async {
    if (!isSupported || isWindows) return;
    await _safe(() => _channel.invokeMethod<bool>('stopLiveSteps'));
  }

  // ---------- Sueño (Android) ----------

  bool get _android => isSupported && !isWindows;

  Future<void> setSleepConfig(String json) async {
    if (!_android) return;
    await _safe(() => _channel.invokeMethod<bool>('setSleepConfig', {'json': json}));
  }

  Future<Map<dynamic, dynamic>?> getSleepState() async {
    if (!_android) return null;
    return _safe(() => _channel.invokeMethod<Map<dynamic, dynamic>>('getSleepState'));
  }

  /// true si es tu código y la alarma se apagó.
  Future<bool> submitWakeCode(String code) async {
    if (!_android) return false;
    return await _safe(() => _channel.invokeMethod<bool>('submitWakeCode', {'code': code})) ?? false;
  }

  Future<void> confirmAwake() async {
    if (!_android) return;
    await _safe(() => _channel.invokeMethod<bool>('confirmAwake'));
  }

  Future<void> openFullScreenSettings() async {
    if (!_android) return;
    await _safe(() => _channel.invokeMethod<bool>('openFullScreenSettings'));
  }

  /// Android: el usuario elige dónde guardar la imagen. false si canceló o falló.
  Future<bool> saveImage(Uint8List bytes, String fileName) async {
    if (!_android) return false;
    return await _safe(() => _channel.invokeMethod<bool>('saveImage', {'bytes': bytes, 'fileName': fileName})) ?? false;
  }

  // ---------- Sonido de la alarma ----------

  /// Android: nombre del tono elegido para la alarma del modo concentración.
  Future<String?> alarmSoundTitle() => _safe(() => _channel.invokeMethod<String>('getAlarmSound'));

  /// Android: abre el selector de tonos del teléfono. null = canceló.
  Future<String?> pickAlarmSound() => _safe(() => _channel.invokeMethod<String>('pickAlarmSound'));

  /// Windows: alarma elegida (1–10).
  void setWindowsAlarmSound(int n) {
    if (isWindows) _notifier.alarmSound = n;
  }

  Future<void> previewWindowsAlarm(int n) async {
    if (isWindows) await _notifier.previewAlarm(n);
  }

  /// La sesión terminó por tiempo: aviso al momento, con alarma si está activada.
  Future<void> focusCompleted({required bool alarm}) async {
    if (isWindows) return _notifier.showFocusDone(alarm: alarm);
    await _safe(() => _channel.invokeMethod<bool>('focusCompleted', {'alarm': alarm}));
  }

  Future<void> setFocusNotices(List<FocusNotice> notices) async {
    if (isWindows) await _notifier.setFocusNotices(notices);
  }

  /// Avisa de la solicitud de desactivar (o de su cancelación, con [at] nulo).
  /// [notice]: textos de la notificación de la espera, ver AppState.disableNoticeTexts.
  Future<void> setDisableRequest(
    DateTime? at, {
    List<String> notice = const [],
    DateTime? openFrom,
    DateTime? openUntil,
  }) async {
    if (isWindows) {
      await _win.setDisableRequest(at);
      await _notifier.setDisableNotices(at == null ? null : openFrom, notice);
      return;
    }
    await _safe(() => _channel.invokeMethod<bool>('setDisableNotice', {
          'notice': notice,
          'openFrom': openFrom?.millisecondsSinceEpoch ?? 0,
          'openUntil': openUntil?.millisecondsSinceEpoch ?? 0,
        }));
  }

  /// Windows: notificación inmediata. Al tocarla se abre [action] (p. ej. 'protection').
  Future<void> showAlert(int id, String title, String body, {String action = 'protection'}) async {
    if (isWindows) await _notifier.show(id, title, body, action);
  }

  /// Android: revisión en segundo plano de versiones nuevas (cada ~12 h).
  /// En Windows la hace la app, que vive en la bandeja.
  Future<void> setUpdateCheck(bool enabled) async {
    if (isWindows || !isSupported) return;
    await _safe(() => _channel.invokeMethod<bool>('setUpdateCheck', {'enabled': enabled}));
  }

  // ---------- Acciones desde notificaciones ----------

  /// Llama a [onAvailable] cuando la app (ya abierta) recibe una acción de una notificación.
  void listenLaunchActions(void Function() onAvailable) {
    if (isWindows) {
      _notifier.listen(onAvailable);
      return;
    }
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launchActionAvailable') onAvailable();
      return null;
    });
  }

  /// Devuelve y borra la acción pendiente (p. ej. 'sos').
  Future<String?> consumeLaunchAction() async {
    if (isWindows) return _notifier.consumeAction();
    return _safe(() => _channel.invokeMethod<String>('consumeLaunchAction'));
  }

  // ---------- Escudo avanzado ----------

  Future<void> setGuardConfig({
    required List<String> keywords,
    required Map<String, String> apps,
    required int nightStart,
    required int nightEnd,
    required DateTime? openFrom,
    required DateTime? openUntil,
  }) async {
    if (isWindows) {
      // Windows: solo las apps y el horario (las palabras clave son del escudo de Android).
      await _win.setBlockedApps(apps, nightStart, nightEnd);
      return;
    }
    await _safe(() => _channel.invokeMethod<bool>('setGuardConfig', {
            'keywords': keywords,
            'apps': apps,
            'nightStart': nightStart,
            'nightEnd': nightEnd,
            'openFrom': openFrom?.millisecondsSinceEpoch ?? 0,
            'openUntil': openUntil?.millisecondsSinceEpoch ?? 0,
          }));
  }

  /// Apps instaladas con icono en el lanzador: [(paquete, nombre)].
  Future<List<(String, String)>> getLaunchableApps() async {
    if (isWindows) return _win.installedPrograms();
    final list = await _safe(() => _channel.invokeListMethod<Map<dynamic, dynamic>>('getLaunchableApps'));
    return [
      for (final m in list ?? const <Map<dynamic, dynamic>>[]) (m['package'] as String, m['label'] as String),
    ];
  }

  /// Android: pide que el ahorro de batería no cierre Focus.
  Future<void> requestIgnoreBattery() => _safe(() => _channel.invokeMethod<bool>('requestIgnoreBattery'));

  /// Android: abre el inicio automático del fabricante (Infinix, Xiaomi…). false = no lo encontró
  /// y abrió la información de la app.
  Future<bool> openAutostart() async => await _safe(() => _channel.invokeMethod<bool>('openAutostart')) ?? false;

  Future<void> openAccessibilitySettings() => _safe(() => _channel.invokeMethod<bool>('openAccessibilitySettings'));

  Future<void> openAppInfo() => _safe(() => _channel.invokeMethod<bool>('openAppInfo'));

  // ---------- Patrones y recordatorios ----------

  /// Momentos en que Focus bloqueó algo (como mucho uno por minuto).
  Future<List<DateTime>> getBlockLog() async {
    final list = await _safe(() => _channel.invokeListMethod<dynamic>('getBlockLog'));
    return [
      for (final ms in list ?? const <dynamic>[]) DateTime.fromMillisecondsSinceEpoch((ms as num).toInt()),
    ];
  }

  Future<void> setReminders(String json) async {
    if (isWindows) return _notifier.schedule(json);
    await _safe(() => _channel.invokeMethod<bool>('setReminders', {'json': json}));
  }

  // ---------- Actualizaciones ----------

  /// Android: ¿puede Focus instalar sus actualizaciones? (permiso "Instalar apps desconocidas").
  Future<bool> canInstallUpdates() async {
    if (!isSupported) return true;
    return await _safe(() => _channel.invokeMethod<bool>('canInstallUpdates')) ?? false;
  }

  Future<void> openInstallSettings() => _safe(() => _channel.invokeMethod<bool>('openInstallSettings'));

  /// Instala el archivo descargado. Android muestra su confirmación; en Windows se
  /// cierra Focus, se ejecuta el instalador (pide permiso de administrador) y Focus
  /// se vuelve a abrir al terminar. Lanza excepción si no se pudo iniciar.
  Future<void> installUpdate(String path) async {
    if (isWindows) {
      // Se espera a que Windows abra el instalador (tras el permiso de administrador)
      // y luego Focus se cierra. El instalador espera a que Focus termine de cerrarse
      // (InitializeSetup en focus.iss) y lo vuelve a abrir al acabar.
      final quoted = path.replaceAll("'", "''");
      final r = await DesktopShell.instance.keepOpen(
        () => Process.run('powershell.exe', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          "\$ErrorActionPreference = 'Stop'; "
              "Start-Process -FilePath '$quoted' -ArgumentList '/SILENT','/SUPPRESSMSGBOXES','/NORESTART'",
        ]),
      );
      if (r.exitCode != 0) {
        throw Exception('No se pudo abrir el instalador. ¿Se canceló el permiso de administrador?');
      }
      await DesktopShell.instance.quit();
      exit(0);
    }
    await _channel.invokeMethod<bool>('installUpdate', {'path': path});
  }

  // ---------- Widget ----------

  Future<void> updateWidget(DateTime streakStart) =>
      _safe(() => _channel.invokeMethod<bool>('updateWidget', {'streakStart': streakStart.millisecondsSinceEpoch}));

  // ---------- Bloqueo con huella / PIN ----------

  Future<bool> canAuthenticate() async {
    if (isWindows) {
      try {
        return await LocalAuthentication().isDeviceSupported();
      } catch (_) {
        return false;
      }
    }
    return await _safe(() => _channel.invokeMethod<bool>('canAuthenticate')) ?? false;
  }

  Future<bool> authenticate(String reason) async {
    if (isWindows) {
      try {
        return await DesktopShell.instance.keepOpen(() => LocalAuthentication().authenticate(localizedReason: reason));
      } catch (_) {
        return false;
      }
    }
    return await _safe(() => _channel.invokeMethod<bool>('authenticate', {'reason': reason})) ?? false;
  }

  // ---------- Copia de seguridad ----------

  /// Pide al usuario dónde guardar la copia (se guarda cifrada).
  /// Devuelve true si se guardó, false si falló y null si canceló.
  Future<bool?> saveBackup(String content, String fileName) async {
    if (isWindows) {
      final loc = await DesktopShell.instance.keepOpen(
        () => getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [XTypeGroup(label: 'Copia de Focus', extensions: ['focus'])],
        ),
      );
      if (loc == null) return null;
      try {
        await File(loc.path).writeAsBytes(BackupCrypto.encrypt(content), flush: true);
        return true;
      } catch (_) {
        return false;
      }
    }
    final r = await _safe(() => _channel.invokeMethod<Object>('saveBackup', {'content': content, 'fileName': fileName}));
    if (r == 'cancelled') return null;
    return r == true;
  }

  /// Pide al usuario el archivo de copia. Devuelve su contenido, '' si no es
  /// una copia válida de Focus, o null si canceló.
  Future<String?> openBackup() async {
    if (isWindows) {
      final file = await DesktopShell.instance.keepOpen(
        () => openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Copia de Focus', extensions: ['focus'])]),
      );
      if (file == null) return null;
      try {
        return BackupCrypto.decrypt(await file.readAsBytes()) ?? '';
      } catch (_) {
        return '';
      }
    }
    return _safe(() => _channel.invokeMethod<String>('openBackup'));
  }

  Future<T?> _safe<T>(Future<T?> Function() call) async {
    if (!isSupported) return null;
    try {
      return await call();
    } on Exception {
      return null;
    }
  }

  Future<void> openVpnSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('openVpnSettings');
    } on Exception {
      // ignorado
    }
  }
}
