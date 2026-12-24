/// Avisos de manipulación en Windows: Focus Guard anota en status.json lo que tuvo
/// que reparar porque alguien lo cambió, y la app lo avisa con una notificación.
/// También avisa si el guardián deja de ejecutarse (tarea borrada o desactivada).
library;

/// Algo que Focus Guard tuvo que reparar.
class GuardTamper {
  const GuardTamper(this.at, this.what);

  final DateTime at;

  /// 'dns', 'policies', 'firewall' o 'hosts'.
  final String what;

  static List<GuardTamper> parse(Object? raw) {
    if (raw is! List) return const [];
    final out = <GuardTamper>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final at = DateTime.tryParse(e['at']?.toString() ?? '');
      final what = e['what']?.toString();
      if (at != null && what != null && what.isNotEmpty) out.add(GuardTamper(at.toUtc(), what));
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  String get label => switch (what) {
        'dns' => 'Se cambiaron los DNS del equipo',
        'policies' => 'Se quitaron las reglas de los navegadores',
        'firewall' => 'Se desactivaron las reglas del firewall',
        'hosts' => 'Se editó el archivo hosts',
        _ => 'Se cambió la protección',
      };
}

class GuardAlert {
  const GuardAlert(this.title, this.body);
  final String title;
  final String body;
}

/// Resultado de revisar el estado del guardián.
class GuardAlertCheck {
  const GuardAlertCheck({this.alerts = const [], this.seenUntil, this.staleNotified = false, this.staleSince});

  final List<GuardAlert> alerts;

  /// Hasta dónde ya se avisó de manipulaciones (se guarda en preferencias).
  final DateTime? seenUntil;

  /// Ya se avisó de que el guardián no se ejecuta (para no repetirlo).
  final bool staleNotified;

  /// Desde cuándo (reloj de la app) se ve el guardián parado.
  final DateTime? staleSince;
}

/// El guardián se ejecuta cada minuto; se avisa si lleva más de esto parado.
const kGuardStaleAfter = Duration(minutes: 10);

/// Al volver de suspensión el guardián tarda un poco en ejecutarse: antes de
/// avisar se espera este tiempo con la app despierta viéndolo parado.
const kGuardStaleConfirm = Duration(minutes: 3);

/// [protectionOn]: la protección debería estar activa (no se desactivó con la espera).
/// [seenUntil] nulo = primera vez: se marca lo anterior como visto sin avisar.
GuardAlertCheck checkGuardAlerts({
  required DateTime now,
  required bool installed,
  required bool protectionOn,
  required DateTime? lastRun,
  required List<GuardTamper> tamper,
  required DateTime? seenUntil,
  required bool staleNotified,
  required DateTime? staleSince,
}) {
  final alerts = <GuardAlert>[];

  var seen = seenUntil;
  final latest = tamper.isEmpty ? null : tamper.last.at;
  if (seen == null) {
    seen = latest ?? now.toUtc();
  } else {
    final fresh = [for (final t in tamper) if (t.at.isAfter(seen)) t];
    if (fresh.isNotEmpty) {
      final kinds = <String>{};
      final labels = [for (final t in fresh) if (kinds.add(t.what)) t.label];
      alerts.add(GuardAlert(
        '🛡️ Alguien cambió la protección',
        '${labels.join('. ')}. Focus Guard ya lo reparó.',
      ));
      seen = fresh.last.at;
    }
  }

  var notified = staleNotified;
  DateTime? since;
  final stale = installed && protectionOn && lastRun != null && now.toUtc().difference(lastRun.toUtc()) > kGuardStaleAfter;
  if (!stale) {
    notified = false;
  } else {
    since = staleSince ?? now;
    if (!notified && now.difference(since) >= kGuardStaleConfirm) {
      alerts.add(const GuardAlert(
        '⚠️ Focus Guard no está funcionando',
        'La protección dejó de aplicarse. Abre Focus › Protección y toca Reparar Focus Guard.',
      ));
      notified = true;
    }
  }

  return GuardAlertCheck(alerts: alerts, seenUntil: seen, staleNotified: notified, staleSince: since);
}
