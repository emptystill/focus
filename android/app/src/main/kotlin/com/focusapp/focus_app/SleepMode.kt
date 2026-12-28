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
import android.provider.Settings
import android.provider.Telephony
import android.telecom.TelecomManager
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Sueño: modo noche (solo lo esencial entre la hora de dormir y la de
 * despertar) y despertador que solo se apaga escaneando tu código QR.
 * La app (Dart) manda la configuración ya aprobada (los cambios que la
 * relajan pasan antes por la espera de 45 min).
 */
object SleepMode {
    private const val PREFS = "sleep_mode"
    private const val KEY_CONFIG = "config"
    private const val KEY_LOG = "log"
    private const val KEY_RING_KIND = "ring_kind"
    private const val KEY_RING_SINCE = "ring_since"
    private const val KEY_RING_ALARM = "ring_alarm"
    private const val KEY_CHECK_AT = "check_at"
    private const val KEY_NIGHT_SHOWN = "night_shown"

    const val ACTION_REFRESH = "com.focusapp.focus_app.SLEEP_REFRESH"
    const val ACTION_WAKE = "com.focusapp.focus_app.SLEEP_WAKE"
    const val ACTION_CHECK = "com.focusapp.focus_app.SLEEP_CHECK"

    const val KIND_WAKE = "wake"
    const val KIND_CHECK = "check"

    private const val CHANNEL = "sleep_night"
    private const val NIGHT_ID = 6001
    private const val WIND_ID = 6002
    private const val WIND_DOWN_MIN = 30

    /** Minutos tras la alarma para la pregunta "¿Sigues despierto?". */
    const val CHECK_AFTER_MS = 5 * 60_000L

    /** Si nadie la apaga, la alarma deja de sonar a los 30 min (cuenta como no cumplida). */
    const val RING_MAX_MS = 30 * 60_000L

    /** Despertarse "a tiempo": apagarla en menos de 10 min. */
    private const val ON_TIME_MS = 10 * 60_000L

    class Config(
        val enabled: Boolean,
        val bed: Int, // minutos desde medianoche
        val wake: Int,
        val days: Set<Int>, // 1 = lunes … 7 = domingo (día en que suena la alarma)
        val night: Boolean,
        val alarm: Boolean,
        val code: String,
        val backup: String,
        val allow: Set<String>,
    )

    @Volatile private var config: Config? = null
    @Volatile private var loaded = false

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun parse(json: String?): Config? {
        if (json.isNullOrBlank()) return null
        return try {
            val o = JSONObject(json)
            fun ints(k: String) = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.getInt(it) }.toSet() } ?: emptySet()
            fun strs(k: String) = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.getString(it) }.toSet() } ?: emptySet()
            Config(
                o.optBoolean("enabled"), o.optInt("bed", 23 * 60), o.optInt("wake", 7 * 60), ints("days"),
                o.optBoolean("night", true), o.optBoolean("alarm", true),
                o.optString("code"), o.optString("backup"), strs("allow"),
            )
        } catch (_: Exception) {
            null
        }
    }

    fun ensureLoaded(c: Context) {
        if (loaded) return
        config = parse(prefs(c).getString(KEY_CONFIG, null))
        loaded = true
    }

    fun save(c: Context, json: String?) {
        prefs(c).edit().putString(KEY_CONFIG, json).apply()
        config = parse(json)
        loaded = true
        allowCache = null
        val cfg = config
        if (cfg == null || !cfg.enabled || !cfg.alarm) {
            cancelCheck(c)
            if (ringKind(c) != null) WakeAlarmService.stop(c)
        }
        refresh(c)
    }

    // ---------------- Horario ----------------

    private fun isoDay(cal: Calendar) = ((cal.get(Calendar.DAY_OF_WEEK) + 5) % 7) + 1

    /** Próxima hora de despertar (en un día elegido) después de [now]; 0 si no hay. */
    fun nextWake(c: Context, now: Long = System.currentTimeMillis()): Long {
        ensureLoaded(c)
        val cfg = config ?: return 0L
        if (!cfg.enabled || cfg.days.isEmpty()) return 0L
        for (d in 0..7) {
            val cal = Calendar.getInstance().apply {
                timeInMillis = now
                add(Calendar.DAY_OF_YEAR, d)
                set(Calendar.HOUR_OF_DAY, cfg.wake / 60)
                set(Calendar.MINUTE, cfg.wake % 60)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            if (cal.timeInMillis > now && isoDay(cal) in cfg.days) return cal.timeInMillis
        }
        return 0L
    }

    private fun nightLengthMs(cfg: Config): Long = (((cfg.wake - cfg.bed) % 1440 + 1440) % 1440) * 60_000L

    /** [inicio, fin] de la noche que termina en la próxima alarma, o null. */
    private fun nightWindow(c: Context, now: Long): LongArray? {
        val cfg = config ?: return null
        val wake = nextWake(c, now)
        if (wake == 0L) return null
        val len = nightLengthMs(cfg)
        if (len == 0L) return null
        return longArrayOf(wake - len, wake)
    }

    fun nightActive(c: Context, now: Long = System.currentTimeMillis()): Boolean {
        ensureLoaded(c)
        val cfg = config ?: return false
        if (!cfg.enabled || !cfg.night) return false
        val w = nightWindow(c, now) ?: return false
        return now >= w[0] && now < w[1]
    }

    fun nightUntil(c: Context): Long = nightWindow(c, System.currentTimeMillis())?.get(1) ?: 0L

    // ---------------- Modo noche: qué apps se permiten ----------------

    @Volatile private var allowCache: Set<String>? = null
    @Volatile private var allowCacheAt = 0L

    /** Lo esencial: inicio, teléfono, mensajes, reloj, teclado y lo que eligió el usuario. */
    private fun allowed(c: Context): Set<String> {
        val now = System.currentTimeMillis()
        allowCache?.let { if (now - allowCacheAt < 10 * 60_000L) return it }
        val set = HashSet<String>()
        set += c.packageName
        config?.allow?.let { set += it }
        val pm = c.packageManager
        try {
            val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
            pm.queryIntentActivities(home, 0).forEach { set += it.activityInfo.packageName }
        } catch (_: Exception) {
        }
        try {
            (c.getSystemService(Context.TELECOM_SERVICE) as TelecomManager).defaultDialerPackage?.let { set += it }
        } catch (_: Exception) {
        }
        try {
            Telephony.Sms.getDefaultSmsPackage(c)?.let { set += it }
        } catch (_: Exception) {
        }
        inputMethod(c)?.let { set += it }
        allowCache = set
        allowCacheAt = now
        return set
    }

    fun inputMethod(c: Context): String? = try {
        Settings.Secure.getString(c.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)?.substringBefore('/')
    } catch (_: Exception) {
        null
    }

    private val ALWAYS = setOf(
        "com.android.systemui", "com.android.settings", "com.android.phone",
        "com.android.dialer", "com.google.android.dialer", "com.samsung.android.dialer",
        "com.android.server.telecom", "com.android.incallui",
        "com.google.android.permissioncontroller", "com.android.permissioncontroller",
    )

    private fun isClock(pkg: String) = pkg.contains("deskclock") || pkg.endsWith(".clock") || pkg.contains(".alarmclock")

    fun blocksPackage(c: Context, pkg: String): Boolean {
        if (!nightActive(c)) return false
        if (pkg in ALWAYS || isClock(pkg) || pkg in allowed(c)) return false
        // Solo apps que se abren desde el cajón: las ventanas internas del sistema no se tocan.
        return try {
            c.packageManager.getLaunchIntentForPackage(pkg) != null
        } catch (_: Exception) {
            false
        }
    }

    /** Mientras suena la alarma solo se permite la pantalla de Focus (y llamadas o teclado). */
    fun allowedWhileRinging(c: Context, pkg: String): Boolean =
        pkg == c.packageName || (pkg in ALWAYS && pkg != "com.android.settings") || pkg == inputMethod(c)

    fun countBlocked(c: Context) {
        val until = nightUntil(c)
        if (until == 0L) return
        val key = "blocked_${dayKey(until)}"
        prefs(c).edit().putInt(key, prefs(c).getInt(key, 0) + 1).apply()
    }

    fun nightUntilText(c: Context): String =
        SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(nightUntil(c)))

    // ---------------- Alarmas y avisos ----------------

    private fun pi(c: Context, action: String, code: Int) = PendingIntent.getBroadcast(
        c, code, Intent(c, SleepReceiver::class.java).setAction(action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun exact(am: AlarmManager, at: Long, p: PendingIntent) {
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p)
        }
    }

    fun openIntent(c: Context, action: String, code: Int): PendingIntent = PendingIntent.getActivity(
        c, code,
        Intent(c, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_ACTION, action)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Programa la alarma, los cambios de la noche y la notificación fija. */
    fun refresh(c: Context) {
        ensureLoaded(c)
        val cfg = config
        val now = System.currentTimeMillis()
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val wakePi = pi(c, ACTION_WAKE, 7400)
        val refreshPi = pi(c, ACTION_REFRESH, 7401)
        am.cancel(wakePi)
        am.cancel(refreshPi)

        // Se reinició el teléfono mientras sonaba: vuelve a sonar.
        val kind = ringKind(c)
        if (kind != null && !WakeAlarmService.running) {
            if (now - prefs(c).getLong(KEY_RING_SINCE, 0L) < RING_MAX_MS) WakeAlarmService.start(c, kind)
            else finishRing(c, missed = true)
        }
        // La pregunta "¿sigues despierto?" quedó pendiente durante un reinicio.
        val checkAt = prefs(c).getLong(KEY_CHECK_AT, 0L)
        if (checkAt > 0) {
            if (checkAt <= now) {
                prefs(c).edit().remove(KEY_CHECK_AT).apply()
                startRing(c, KIND_CHECK)
            } else {
                exact(am, checkAt, pi(c, ACTION_CHECK, 7402))
            }
        }

        if (cfg == null || !cfg.enabled) {
            nm.cancel(NIGHT_ID)
            nm.cancel(WIND_ID)
            return
        }
        val wake = nextWake(c, now)
        if (wake > 0 && cfg.alarm) {
            am.setAlarmClock(AlarmManager.AlarmClockInfo(wake, openIntent(c, "sleep", 7403)), wakePi)
        }

        val win = nightWindow(c, now)
        val active = cfg.night && win != null && now >= win[0]
        if (active) {
            nm.cancel(WIND_ID)
            val shown = prefs(c).getLong(KEY_NIGHT_SHOWN, 0L)
            postNight(c, nm, win!![1], alert = shown != win[1])
            prefs(c).edit().putLong(KEY_NIGHT_SHOWN, win[1]).apply()
        } else {
            nm.cancel(NIGHT_ID)
        }
        // Próximo cambio: aviso 30 min antes, inicio de la noche o su final.
        val marks = mutableListOf<Long>()
        if (win != null && cfg.night) {
            marks += win[0] - WIND_DOWN_MIN * 60_000L
            marks += win[0]
            marks += win[1]
        }
        val next = marks.filter { it > now + 1000 }.minOrNull()
        if (next != null) exact(am, next + 500, refreshPi)
        // Aviso para irse a dormir.
        if (win != null && cfg.night && !active && now >= win[0] - WIND_DOWN_MIN * 60_000L - 60_000L) {
            postWindDown(c, nm, win[0])
        }
    }

    private fun channel(nm: NotificationManager) {
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Modo noche", NotificationManager.IMPORTANCE_DEFAULT))
        }
    }

    private fun builder(c: Context): Notification.Builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else {
        @Suppress("DEPRECATION")
        Notification.Builder(c)
    }

    private fun postNight(c: Context, nm: NotificationManager, until: Long, alert: Boolean) {
        channel(nm)
        val time = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(until))
        val b = builder(c)
            .setContentTitle("🌙 Modo noche")
            .setContentText("Hora de descansar. El teléfono vuelve a la normalidad a las $time.")
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentIntent(openIntent(c, "sleep", 7404))
            .setOngoing(true)
            .setOnlyAlertOnce(!alert)
            .setShowWhen(true).setWhen(until).setUsesChronometer(true)
        if (Build.VERSION.SDK_INT >= 24) b.setChronometerCountDown(true)
        try {
            nm.notify(NIGHT_ID, b.build())
        } catch (_: SecurityException) {
        }
    }

    private fun postWindDown(c: Context, nm: NotificationManager, start: Long) {
        channel(nm)
        val time = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(start))
        try {
            nm.notify(
                WIND_ID,
                builder(c)
                    .setContentTitle("🌙 En 30 minutos empieza tu modo noche")
                    .setContentText("A las $time el teléfono solo dejará lo esencial. Ve cerrando lo que estés haciendo.")
                    .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                    .setContentIntent(openIntent(c, "sleep", 7405))
                    .setAutoCancel(true)
                    .build(),
            )
        } catch (_: SecurityException) {
        }
    }

    // ---------------- Despertador ----------------

    fun ringKind(c: Context): String? = prefs(c).getString(KEY_RING_KIND, null)

    /** Llegó la hora: empieza a sonar (si sigue activado). */
    fun onWake(c: Context) {
        ensureLoaded(c)
        val cfg = config
        if (cfg != null && cfg.enabled && cfg.alarm) {
            val now = System.currentTimeMillis()
            prefs(c).edit().putLong(KEY_RING_ALARM, now).apply()
            addLog(c, JSONObject().put("day", dayKey(now)).put("alarm", now))
            startRing(c, KIND_WAKE)
        }
        refresh(c)
    }

    fun onCheck(c: Context) {
        prefs(c).edit().remove(KEY_CHECK_AT).apply()
        ensureLoaded(c)
        val cfg = config
        if (cfg != null && cfg.enabled && cfg.alarm) startRing(c, KIND_CHECK)
    }

    private fun startRing(c: Context, kind: String) {
        prefs(c).edit().putString(KEY_RING_KIND, kind).putLong(KEY_RING_SINCE, System.currentTimeMillis()).apply()
        WakeAlarmService.start(c, kind)
    }

    private fun norm(s: String) = s.trim().uppercase().replace(" ", "").replace("-", "")

    /** QR escaneado o código de respaldo escrito: true si es el tuyo y la alarma se apaga. */
    fun submitCode(c: Context, code: String): Boolean {
        ensureLoaded(c)
        val cfg = config ?: return false
        if (ringKind(c) != KIND_WAKE) return false
        val ok = (cfg.code.isNotEmpty() && code.trim() == cfg.code) ||
            (cfg.backup.isNotEmpty() && norm(code) == norm(cfg.backup))
        if (!ok) return false
        val now = System.currentTimeMillis()
        updateLastLog(c) { it.put("stop", now) }
        clearRing(c)
        WakeAlarmService.stop(c)
        val at = now + CHECK_AFTER_MS
        prefs(c).edit().putLong(KEY_CHECK_AT, at).apply()
        exact(c.getSystemService(Context.ALARM_SERVICE) as AlarmManager, at, pi(c, ACTION_CHECK, 7402))
        return true
    }

    /** "Estoy despierto". */
    fun confirmAwake(c: Context): Boolean {
        if (ringKind(c) != KIND_CHECK) return false
        updateLastLog(c) { it.put("confirmed", System.currentTimeMillis()) }
        clearRing(c)
        WakeAlarmService.stop(c)
        return true
    }

    /** La alarma sonó 30 min sin respuesta. */
    fun finishRing(c: Context, missed: Boolean) {
        if (missed) updateLastLog(c) { if (!it.has("stop") || ringKind(c) == KIND_CHECK) it.put("missed", true) }
        clearRing(c)
    }

    private fun clearRing(c: Context) {
        prefs(c).edit().remove(KEY_RING_KIND).remove(KEY_RING_SINCE).apply()
    }

    private fun cancelCheck(c: Context) {
        prefs(c).edit().remove(KEY_CHECK_AT).apply()
        (c.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pi(c, ACTION_CHECK, 7402))
    }

    // ---------------- Registro ----------------

    private fun dayKey(ts: Long) = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(ts))

    private fun readLog(c: Context): JSONArray = try {
        JSONArray(prefs(c).getString(KEY_LOG, "[]"))
    } catch (_: Exception) {
        JSONArray()
    }

    private fun writeLog(c: Context, a: JSONArray) {
        val trimmed = JSONArray()
        val start = maxOf(0, a.length() - 60)
        for (i in start until a.length()) trimmed.put(a.get(i))
        prefs(c).edit().putString(KEY_LOG, trimmed.toString()).apply()
    }

    private fun addLog(c: Context, o: JSONObject) {
        val a = readLog(c)
        // Una entrada por día: si ya sonó hoy (p. ej. tras un reinicio), se reemplaza.
        if (a.length() > 0 && a.getJSONObject(a.length() - 1).optString("day") == o.optString("day")) {
            a.remove(a.length() - 1)
        }
        a.put(o)
        writeLog(c, a)
    }

    private fun updateLastLog(c: Context, f: (JSONObject) -> Unit) {
        val a = readLog(c)
        if (a.length() == 0) return
        val o = a.getJSONObject(a.length() - 1)
        f(o)
        writeLog(c, a)
    }

    /** Restaurar una copia: se añaden las mañanas que no estén ya (por día). */
    fun importLog(c: Context, json: String) {
        val incoming = try {
            JSONArray(json)
        } catch (_: Exception) {
            return
        }
        val current = readLog(c)
        val byDay = sortedMapOf<String, JSONObject>()
        for (i in 0 until incoming.length()) {
            val o = incoming.optJSONObject(i) ?: continue
            val day = o.optString("day")
            if (day.isEmpty()) continue
            // "blocked" y "onTime" se calculan al leer: se guardan los intentos aparte.
            val blocked = o.optInt("blocked", 0)
            if (blocked > 0) {
                val key = "blocked_$day"
                prefs(c).edit().putInt(key, maxOf(blocked, prefs(c).getInt(key, 0))).apply()
            }
            o.remove("blocked")
            o.remove("onTime")
            byDay[day] = o
        }
        for (i in 0 until current.length()) {
            val o = current.getJSONObject(i)
            byDay[o.optString("day")] = o // lo del teléfono manda
        }
        val merged = JSONArray()
        byDay.values.forEach { merged.put(it) }
        writeLog(c, merged)
    }

    /** Mañanas registradas con los intentos de abrir apps esa noche. */
    fun log(c: Context): String {
        val a = readLog(c)
        val p = prefs(c)
        for (i in 0 until a.length()) {
            val o = a.getJSONObject(i)
            o.put("blocked", p.getInt("blocked_${o.optString("day")}", 0))
            val alarm = o.optLong("alarm")
            val stop = o.optLong("stop")
            o.put("onTime", stop > 0 && stop - alarm <= ON_TIME_MS && !o.optBoolean("missed"))
        }
        return a.toString()
    }

    fun status(c: Context): Map<String, Any?> {
        ensureLoaded(c)
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return mapOf(
            "ringing" to ringKind(c),
            "ringSince" to prefs(c).getLong(KEY_RING_SINCE, 0L),
            "nextWake" to nextWake(c),
            "nightActive" to nightActive(c),
            "nightUntil" to nightUntil(c),
            "fullScreenOk" to (Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent()),
            "log" to log(c),
        )
    }
}

class SleepReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            SleepMode.ACTION_WAKE -> SleepMode.onWake(context)
            SleepMode.ACTION_CHECK -> SleepMode.onCheck(context)
            else -> SleepMode.refresh(context)
        }
    }
}
