import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications_windows/flutter_local_notifications_windows.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/milestones.dart';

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

  /// Notificación inmediata. Al tocarla se abre [payload] (p. ej. 'protection').
  Future<void> show(int id, String title, String body, String payload) async {
    if (!await _init()) return;
    try {
      await _plugin.show(id: id, title: title, body: body, payload: payload);
    } catch (_) {}
  }

  /// Sonidos de alarma de Windows (Alarma 1 a 10). Un archivo propio solo se
  /// permite a apps empaquetadas (MSIX), no con el instalador de Focus.
  static const alarmSounds = [
    WindowsNotificationSound.alarm1, WindowsNotificationSound.alarm2, WindowsNotificationSound.alarm3,
    WindowsNotificationSound.alarm4, WindowsNotificationSound.alarm5, WindowsNotificationSound.alarm6,
    WindowsNotificationSound.alarm7, WindowsNotificationSound.alarm8, WindowsNotificationSound.alarm9,
    WindowsNotificationSound.alarm10,
  ];

  /// Alarma elegida (1–10).
  int alarmSound = 1;

  WindowsNotificationSound get _sound => alarmSounds[(alarmSound - 1).clamp(0, alarmSounds.length - 1)];

  /// Fin de la sesión: modo alarma (se queda en pantalla) con el sonido de alarma en bucle.
  WindowsNotificationDetails get _alarm => WindowsNotificationDetails(
        scenario: WindowsNotificationScenario.alarm,
        audio: WindowsNotificationAudio.preset(sound: _sound, shouldLoop: true),
        actions: const [WindowsAction(content: 'Detener', arguments: 'focus')],
      );

  /// Para escuchar una alarma antes de elegirla (suena una vez).
  Future<void> previewAlarm(int n) async {
    if (!await _init()) return;
    try {
      await _plugin.show(
        id: 9598,
        title: '🔔 Alarma $n',
        body: 'Así sonará al terminar la sesión de concentración.',
        payload: 'focus',
        notificationDetails: WindowsNotificationDetails(
          audio: WindowsNotificationAudio.preset(sound: alarmSounds[(n - 1).clamp(0, 9)]),
        ),
      );
    } catch (_) {}
  }

  /// Fin de la sesión, al momento (la app la cierra al llegar la hora).
  Future<void> showFocusDone({required bool alarm}) async {
    if (!await _init()) return;
    try {
      await _plugin.show(
        id: 9599,
        title: '🎉 ¡Sesión completada!',
        body: 'Buen trabajo. Tómate un respiro: te lo ganaste.',
        payload: 'focus',
        notificationDetails: alarm ? _alarm : null,
      );
    } catch (_) {}
  }

  String _remindersJson = '[]';
  DateTime? _openFrom;
  List<String> _notice = const [];
  List<FocusNotice> _focus = const [];

  /// Avisos del modo concentración (fin de la sesión, descansos, fin de la pausa).
  Future<void> setFocusNotices(List<FocusNotice> notices) async {
    _focus = notices;
    await _reschedule();
  }

  /// [json]: la misma lista que usa Android (id, weekday 0 = diario / 1–7 ISO,
  /// hour, minute, title, text, action; o kind 'motivation' / 'milestones').
  Future<void> schedule(String json) async {
    _remindersJson = json;
    await _reschedule();
  }

  /// Avisos durante la espera para desactivar: a los 15, 30 y 45 min.
  /// [openFrom]: cuándo se cumple la espera (nulo = no hay solicitud).
  Future<void> setDisableNotices(DateTime? openFrom, List<String> notice) async {
    if (_openFrom == openFrom && listEquals(_notice, notice)) return;
    _openFrom = openFrom;
    _notice = notice;
    await _reschedule();
  }

  Future<void> _reschedule() async {
    if (!await _init()) return;
    try {
      for (final p in await _plugin.pendingNotificationRequests()) {
        await _plugin.cancel(id: p.id);
      }
      final now = DateTime.now();
      final soon = now.add(const Duration(minutes: 1));
      Future<void> at(int id, DateTime when, String? title, String? body, String? payload,
          {WindowsNotificationDetails? details}) async {
        if (!when.isAfter(soon)) return;
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime.from(when, tz.UTC),
          payload: payload,
          notificationDetails: details,
        );
      }

      final list = (jsonDecode(_remindersJson) as List<dynamic>).cast<Map<String, dynamic>>();
      final today = DateTime(now.year, now.month, now.day);
      final end = today.add(const Duration(days: _days));
      final rnd = Random();
      for (final r in list) {
        final id = (r['id'] as num).toInt();
        final kind = r['kind'] as String? ?? '';
        final start = DateTime.fromMillisecondsSinceEpoch((r['streakStart'] as num?)?.toInt() ?? 0);
        if (kind == 'milestones') {
          final items = (r['items'] as List<dynamic>).cast<Map<String, dynamic>>();
          for (var i = 0; i < items.length; i++) {
            final when = start.add(Duration(hours: (items[i]['h'] as num).toInt()));
            if (when.isAfter(end)) break;
            await at(9000 + i, when, items[i]['title'] as String?, items[i]['text'] as String?, '');
          }
          continue;
        }
        for (var d = 0; d < _days; d++) {
          final day = DateTime(today.year, today.month, today.day + d);
          final weekday = (r['weekday'] as num).toInt();
          if (weekday != 0 && weekday != day.weekday) continue;
          final when =
              DateTime(day.year, day.month, day.day, (r['hour'] as num).toInt(), (r['minute'] as num).toInt());
          var title = r['title'] as String?;
          var body = r['text'] as String?;
          if (kind == 'motivation') {
            final quotes = (r['quotes'] as List<dynamic>).cast<String>();
            title = streakTitle(when.difference(start));
            body = quotes.isEmpty ? null : quotes[rnd.nextInt(quotes.length)];
          }
          await at(id * 100 + d, when, title, body, r['action'] as String?);
        }
      }

      for (var i = 0; i < _focus.length && i < 50; i++) {
        final n = _focus[i];
        await at(9500 + i, n.at, n.title, n.body, 'focus', details: n.alarm ? _alarm : null);
      }

      final openFrom = _openFrom;
      if (openFrom != null && _notice.length >= 4) {
        const title = '⏳ Desactivación en espera';
        await at(9900, openFrom.subtract(const Duration(minutes: 30)), title, _notice[1], 'protection');
        await at(9901, openFrom.subtract(const Duration(minutes: 15)), title, _notice[2], 'protection');
        await at(9902, openFrom, '🔓 La espera terminó', _notice[3], 'protection');
      }
    } catch (_) {
      // Sin notificaciones no se rompe nada: la revisión sigue en la app.
    }
  }
}

/// Un aviso programado del modo concentración.
class FocusNotice {
  const FocusNotice(this.at, this.title, this.body, {this.alarm = false});

  final DateTime at;
  final String title;
  final String body;

  /// Suena la alarma del sistema en bucle hasta detenerla (fin de la sesión).
  final bool alarm;
}
