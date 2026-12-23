import 'dart:convert';

import 'package:flutter_local_notifications_windows/flutter_local_notifications_windows.dart';
import 'package:timezone/timezone.dart' as tz;

/// Recordatorios en Windows (notificaciones del sistema).
///
/// Windows solo admite avisos sueltos a una hora exacta (no repetidos), así que
/// se programan los de los próximos [_days] días y se renuevan cada vez que se
/// abre Focus o cambian los ajustes.
class WindowsNotifier {
  static const _days = 14;

  final _plugin = FlutterLocalNotificationsWindows();
  bool _ready = false;
  String? _pendingAction;
  void Function()? _onAction;

  Future<bool> _init() async {
    if (_ready) return true;
    try {
      _ready = await _plugin.initialize(
        settings: const WindowsInitializationSettings(
          appName: 'Focus',
          appUserModelId: 'FocusApp.Focus',
          guid: '6f0b6c2e-4d1a-4f7e-9b3c-2a8e5d9c1f40',
        ),
        onDidReceiveNotificationResponse: (r) {
          _pendingAction = r.payload;
          _onAction?.call();
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        _pendingAction = launch?.notificationResponse?.payload;
      }
    } catch (_) {
      _ready = false;
    }
    return _ready;
  }

  /// Avisa cuando se toca una notificación con la app abierta.
  Future<void> listen(void Function() onAction) async {
    _onAction = onAction;
    await _init();
  }

  /// Devuelve y borra la acción de la última notificación tocada (p. ej. 'sos').
  Future<String?> consumeAction() async {
    await _init();
    final a = _pendingAction;
    _pendingAction = null;
    return a;
  }

  /// [json]: la misma lista que usa Android (id, weekday 0 = diario / 1–7 ISO,
  /// hour, minute, title, text, action).
  Future<void> schedule(String json) async {
    if (!await _init()) return;
    try {
      for (final p in await _plugin.pendingNotificationRequests()) {
        await _plugin.cancel(id: p.id);
      }
      final list = (jsonDecode(json) as List<dynamic>).cast<Map<String, dynamic>>();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      for (var d = 0; d < _days; d++) {
        final day = DateTime(today.year, today.month, today.day + d);
        for (final r in list) {
          final weekday = (r['weekday'] as num).toInt();
          if (weekday != 0 && weekday != day.weekday) continue;
          final at = DateTime(day.year, day.month, day.day, (r['hour'] as num).toInt(), (r['minute'] as num).toInt());
          if (!at.isAfter(now.add(const Duration(minutes: 1)))) continue;
          await _plugin.zonedSchedule(
            id: (r['id'] as num).toInt() * 100 + d,
            title: r['title'] as String?,
            body: r['text'] as String?,
            scheduledDate: tz.TZDateTime.from(at, tz.UTC),
            payload: r['action'] as String?,
          );
        }
      }
    } catch (_) {
      // Sin notificaciones no se rompe nada: la revisión sigue en la app.
    }
  }
}
