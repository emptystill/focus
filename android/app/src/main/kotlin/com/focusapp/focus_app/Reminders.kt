package com.focusapp.focus_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import kotlin.random.Random

/** Momentos en los que Focus bloqueó algo (para detectar horas de riesgo). */
object BlockLog {
    private const val KEY = "block_log"
    private const val MAX = 300
    private const val MIN_GAP_MS = 60_000L // una página genera muchos bloqueos: uno por minuto basta

    @Synchronized
    fun record(context: Context) {
        val prefs = prefs(context)
        val list = read(prefs.getString(KEY, "") ?: "")
        val now = System.currentTimeMillis()
        if (list.isNotEmpty() && now - list.last() < MIN_GAP_MS) return
        val updated = (list + now).takeLast(MAX)
        prefs.edit().putString(KEY, updated.joinToString(",")).apply()
    }

    fun all(context: Context): List<Long> = read(prefs(context).getString(KEY, "") ?: "")

    private fun read(raw: String): List<Long> = raw.split(',').mapNotNull { it.toLongOrNull() }

    private fun prefs(context: Context) =
        context.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
}

/**
 * Recordatorios locales (compromiso de la mañana, revisión de la noche, horas de riesgo).
 * Flutter envía la lista completa; aquí se programan con AlarmManager y se
 * reprograman al dispararse y al reiniciar el teléfono.
 */
object Reminders {
    private const val KEY = "reminders_json"
    private const val KEY_IDS = "reminders_ids"
    private const val CHANNEL = "focus_reminders"
    private const val WINDOW_MS = 10 * 60 * 1000L
    const val EXTRA_ID = "reminder_id"

    fun setAll(context: Context, json: String) {
        val prefs = prefs(context)
        // Cancela los anteriores.
        prefs.getStringSet(KEY_IDS, emptySet())?.forEach { id ->
            id.toIntOrNull()?.let { cancel(context, it) }
        }
        val list = parse(json)
        prefs.edit()
            .putString(KEY, json)
            .putStringSet(KEY_IDS, list.map { it.getInt("id").toString() }.toSet())
            .apply()
        list.forEach { schedule(context, it) }
    }

    fun scheduleAll(context: Context) {
        parse(prefs(context).getString(KEY, "[]") ?: "[]").forEach { schedule(context, it) }
    }

    fun find(context: Context, id: Int): JSONObject? =
        parse(prefs(context).getString(KEY, "[]") ?: "[]").firstOrNull { it.getInt("id") == id }

    fun schedule(context: Context, r: JSONObject) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val trigger = if (r.optString("kind") == KIND_MILESTONES) {
            nextMilestone(context, r)?.second ?: return
        } else {
            nextTrigger(r.getInt("weekday"), r.getInt("hour"), r.getInt("minute"))
        }
        am.setWindow(AlarmManager.RTC_WAKEUP, trigger, WINDOW_MS, pending(context, r.getInt("id")))
    }

    private const val KIND_MOTIVATION = "motivation"
    private const val KIND_MILESTONES = "milestones"
    private const val HOUR_MS = 60 * 60 * 1000L
    private const val KEY_MILESTONE_DONE = "milestone_done" // "inicio|horas" del último logro avisado

    /** Inicio de la racha: el del widget (se actualiza al instante) o el del recordatorio. */
    private fun streakStart(context: Context, r: JSONObject): Long {
        val w = prefs(context).getLong(StreakWidget.KEY_STREAK_START, 0L)
        return if (w > 0) w else r.optLong("streakStart", 0L)
    }

    private fun milestones(r: JSONObject): List<JSONObject> {
        val arr = r.optJSONArray("items") ?: return emptyList()
        return (0 until arr.length()).map { arr.getJSONObject(it) }
    }

    /** El próximo logro que aún no ha llegado y su hora. */
    private fun nextMilestone(context: Context, r: JSONObject): Pair<JSONObject, Long>? {
        val start = streakStart(context, r)
        if (start <= 0) return null
        val now = System.currentTimeMillis()
        return milestones(r).asSequence()
            .map { it to start + it.getLong("h") * HOUR_MS }
            .firstOrNull { it.second > now }
    }

    /** "🔥 3 días y 5 horas de racha" (igual que streakTitle en Dart). */
    private fun streakTitle(ms: Long): String {
        val totalHours = ms / HOUR_MS
        if (totalHours < 1) return "🔥 Tu racha está empezando"
        val days = totalHours / 24
        val hours = totalHours % 24
        fun h(n: Long) = if (n == 1L) "1 hora" else "$n horas"
        if (days == 0L) return "🔥 ${h(hours)} de racha"
        val dd = if (days == 1L) "1 día" else "$days días"
        return if (hours == 0L) "🔥 $dd de racha" else "🔥 $dd y ${h(hours)} de racha"
    }

    private fun cancel(context: Context, id: Int) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(pending(context, id))
    }

    private fun pending(context: Context, id: Int): PendingIntent = PendingIntent.getBroadcast(
        context,
        5000 + id,
        Intent(context, ReminderReceiver::class.java).putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** weekday: 0 = todos los días; 1 = lunes … 7 = domingo. */
    private fun nextTrigger(weekday: Int, hour: Int, minute: Int): Long {
        val now = System.currentTimeMillis()
        val c = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val target = if (weekday in 1..7) (weekday % 7) + 1 else -1 // ISO -> Calendar (domingo = 1)
        for (i in 0..7) {
            if (c.timeInMillis > now && (target == -1 || c.get(Calendar.DAY_OF_WEEK) == target)) break
            c.add(Calendar.DAY_OF_YEAR, 1)
        }
        return c.timeInMillis
    }

    fun show(context: Context, r: JSONObject) {
        var title = r.optString("title")
        var text = r.optString("text")
        when (r.optString("kind")) {
            KIND_MOTIVATION -> {
                val start = streakStart(context, r)
                if (start <= 0) return
                title = streakTitle(System.currentTimeMillis() - start)
                val quotes = r.optJSONArray("quotes")
                text = if (quotes != null && quotes.length() > 0) quotes.getString(Random.nextInt(quotes.length())) else ""
            }
            KIND_MILESTONES -> {
                val start = streakStart(context, r)
                if (start <= 0) return
                val now = System.currentTimeMillis() + 60_000L // la alarma puede llegar un poco antes
                val reached = milestones(r).lastOrNull { start + it.getLong("h") * HOUR_MS <= now } ?: return
                val key = "$start|${reached.getLong("h")}"
                val p = prefs(context)
                if (p.getString(KEY_MILESTONE_DONE, "") == key) return
                // Si el logro es viejo (p. ej. tras restaurar una copia), no se avisa.
                if (now - (start + reached.getLong("h") * HOUR_MS) > 12 * HOUR_MS) {
                    p.edit().putString(KEY_MILESTONE_DONE, key).apply()
                    return
                }
                p.edit().putString(KEY_MILESTONE_DONE, key).apply()
                title = reached.optString("title")
                text = reached.optString("text")
            }
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Recordatorios", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        val open = PendingIntent.getActivity(
            context,
            6000 + r.getInt("id"),
            Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ACTION, r.optString("action", ""))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val n = builder
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify(2000 + r.getInt("id"), n)
    }

    private fun parse(json: String): List<JSONObject> = try {
        val arr = JSONArray(json)
        (0 until arr.length()).map { arr.getJSONObject(it) }
    } catch (_: Exception) {
        emptyList()
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(Reminders.EXTRA_ID, -1)
        val r = Reminders.find(context, id) ?: return
        Reminders.show(context, r)
        Reminders.schedule(context, r) // siguiente ocurrencia
    }
}
