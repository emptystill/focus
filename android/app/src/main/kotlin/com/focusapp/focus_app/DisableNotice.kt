package com.focusapp.focus_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import org.json.JSONArray

/**
 * Notificación fija con la cuenta regresiva de la espera para desactivar Focus,
 * para no tener que dejar la app abierta. Cambia de mensaje a los 15 y 30 min,
 * avisa cuando se cumple la espera y desaparece al cerrarse la ventana para confirmar.
 * Los textos los envía Flutter (AppState.disableNoticeTexts).
 */
object DisableNotice {
    private const val CHANNEL = "focus_disable"
    private const val NOTIF_ID = 3001
    private const val KEY_FROM = "notice_open_from"
    private const val KEY_UNTIL = "notice_open_until"
    private const val KEY_TEXTS = "notice_texts"
    private const val KEY_PHASE = "notice_phase"
    private const val STEP_MS = 15 * 60 * 1000L
    private const val WAIT_MS = 3 * STEP_MS // 45 min

    fun set(context: Context, openFrom: Long, openUntil: Long, texts: List<String>) {
        val p = prefs(context)
        val changed = p.getLong(KEY_FROM, 0L) != openFrom
        val edit = p.edit()
            .putLong(KEY_FROM, openFrom)
            .putLong(KEY_UNTIL, openUntil)
            .putString(KEY_TEXTS, JSONArray(texts).toString())
        if (changed) edit.remove(KEY_PHASE) // solicitud nueva: la primera vez sí suena
        edit.apply()
        refresh(context)
    }

    /** Muestra, actualiza o quita la notificación según la hora, y programa el siguiente cambio. */
    fun refresh(context: Context) {
        val p = prefs(context)
        val from = p.getLong(KEY_FROM, 0L)
        val until = p.getLong(KEY_UNTIL, 0L)
        val now = System.currentTimeMillis()
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(alarm(context))

        if (from <= 0L || now >= until) {
            nm.cancel(NOTIF_ID)
            p.edit().remove(KEY_PHASE).apply()
            return
        }
        val texts = try {
            val arr = JSONArray(p.getString(KEY_TEXTS, "[]"))
            (0 until arr.length()).map { arr.getString(it) }
        } catch (_: Exception) {
            emptyList()
        }

        // Fase: 0, 1, 2 = cada tramo de 15 min de la espera; 3 = espera cumplida.
        val phase = if (now >= from) 3 else ((now - (from - WAIT_MS)) / STEP_MS).toInt().coerceIn(0, 2)
        val next = if (phase == 3) until else from - WAIT_MS + (phase + 1) * STEP_MS
        val text = texts.getOrNull(phase) ?: ""
        val title = if (phase == 3) "🔓 La espera terminó" else "⏳ Desactivación en espera"
        val firstShow = p.getInt(KEY_PHASE, -1) != phase
        p.edit().putInt(KEY_PHASE, phase).apply()

        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Espera para desactivar", NotificationManager.IMPORTANCE_HIGH),
            )
        }
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }
        val keep = Notification.Action.Builder(
            Icon.createWithResource(context, android.R.drawable.ic_lock_lock),
            "Mantener la protección",
            open(context, "cancel_disable", 1),
        ).build()
        builder
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open(context, "protection", 0))
            .addAction(keep)
            .setOngoing(true)
            .setOnlyAlertOnce(!firstShow)
            .setShowWhen(true)
            .setWhen(if (phase == 3) until else from)
            .setUsesChronometer(true)
            .setCategory(Notification.CATEGORY_REMINDER)
        if (Build.VERSION.SDK_INT >= 24) builder.setChronometerCountDown(true)
        if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(until - now)
        try {
            nm.notify(NOTIF_ID, builder.build())
        } catch (_: SecurityException) {
            // Sin permiso de notificaciones: la espera sigue visible dentro de la app.
        }

        val pi = alarm(context)
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pi)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pi)
        }
    }

    private fun open(context: Context, action: String, code: Int): PendingIntent = PendingIntent.getActivity(
        context,
        7000 + code,
        Intent(context, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_ACTION, action)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun alarm(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        7100,
        Intent(context, DisableNoticeReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun prefs(context: Context) =
        context.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
}

class DisableNoticeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = DisableNotice.refresh(context)
}
