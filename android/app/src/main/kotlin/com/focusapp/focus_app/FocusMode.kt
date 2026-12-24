package com.focusapp.focus_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/**
 * Modo concentración en Android. La app (Dart) pasa la sesión con todas sus
 * ventanas de trabajo; desde aquí se aplica aunque Focus esté cerrado:
 *  - la VPN responde "no existe" a los sitios de la sesión ([blocksDomain]);
 *  - el escudo de accesibilidad saca de las apps y juegos de la sesión
 *    ([blocksPackage]) y de esos sitios en el navegador ([blocksUrl]);
 *  - una notificación fija muestra la cuenta atrás y cambia sola entre
 *    concentración, descanso y pausa (alarmas en cada cambio).
 */
object FocusMode {
    private const val PREFS = "focus_mode"
    private const val KEY_SESSION = "session"
    private const val KEY_LAST = "last_state"
    private const val CHANNEL = "focus_session"
    private const val NOTIF_ID = 5001
    private const val DONE_ID = 5002
    private const val ALARM_CHANNEL = "focus_alarm"
    private const val ALARM_TIMEOUT_MS = 60_000L
    const val ACTION_STOP_ALARM = "com.focusapp.focus_app.STOP_FOCUS_ALARM"

    /** Sonido elegido: sin valor = alarma predeterminada del teléfono; "" = silencio. */
    private const val KEY_SOUND = "alarm_sound"

    private fun defaultAlarm(): Uri? = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

    /** null = silencio. */
    fun alarmSound(c: Context): Uri? {
        val v = prefs(c).getString(KEY_SOUND, null) ?: return defaultAlarm()
        return if (v.isEmpty()) null else Uri.parse(v)
    }

    fun alarmSoundIsDefault(c: Context) = prefs(c).getString(KEY_SOUND, null) == null

    /** [uri] null = silencio; [isDefault] = volver a la alarma del teléfono. */
    fun setAlarmSound(c: Context, uri: Uri?, isDefault: Boolean) {
        prefs(c).edit().apply {
            if (isDefault) remove(KEY_SOUND) else putString(KEY_SOUND, uri?.toString() ?: "")
        }.apply()
    }

    fun alarmSoundTitle(c: Context): String {
        if (alarmSoundIsDefault(c)) return "Alarma del teléfono"
        val uri = alarmSound(c) ?: return "Sin sonido (solo vibra)"
        return try {
            RingtoneManager.getRingtone(c, uri)?.getTitle(c) ?: "Tono elegido"
        } catch (_: Exception) {
            "Tono elegido"
        }
    }

    /**
     * El sonido de un canal no se puede cambiar después de crearlo: cada sonido
     * tiene su canal y se borran los de sonidos anteriores.
     */
    private fun alarmChannel(c: Context, nm: NotificationManager, sound: Uri?, attrs: AudioAttributes): String {
        val id = when {
            alarmSoundIsDefault(c) -> ALARM_CHANNEL
            sound == null -> "${ALARM_CHANNEL}_silent"
            else -> "${ALARM_CHANNEL}_${Integer.toHexString(sound.toString().hashCode())}"
        }
        if (Build.VERSION.SDK_INT >= 26) {
            for (ch in nm.notificationChannels) {
                if (ch.id.startsWith(ALARM_CHANNEL) && ch.id != id) nm.deleteNotificationChannel(ch.id)
            }
            nm.createNotificationChannel(
                NotificationChannel(id, "Alarma del modo concentración", NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(sound, if (sound == null) null else attrs)
                    enableVibration(true)
                },
            )
        }
        return id
    }

    /** Una pausa "hasta que la reanudes" llega como 12 h: no se muestra cuenta atrás. */
    private const val OPEN_PAUSE_MS = 6 * 60 * 60 * 1000L

    /** Nunca se bloquean (romperían el teléfono o impedirían llamar). */
    private val NEVER = setOf(
        "com.android.systemui", "com.android.settings", "com.android.phone",
        "com.android.dialer", "com.google.android.dialer", "com.samsung.android.dialer",
        "com.android.server.telecom", "com.google.android.permissioncontroller",
        "com.android.permissioncontroller",
    )

    enum class Kind { NONE, ACTIVE, BREAK, PAUSED, DONE }

    data class State(val kind: Kind, val until: Long = 0L)

    private class Session(
        val windows: List<LongArray>, // [inicio, fin]; fin < 0 = sin límite
        val pausedUntil: Long,
        val domains: Set<String>,
        val allow: Set<String>,
        val packages: Set<String>,
        val games: Boolean,
        val alarm: Boolean,
    )

    @Volatile private var session: Session? = null
    @Volatile private var loaded = false
    private val gameCache = ConcurrentHashMap<String, Boolean>()

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun parse(json: String?): Session? {
        if (json.isNullOrBlank()) return null
        return try {
            val o = JSONObject(json)
            fun set(key: String): Set<String> {
                val a = o.optJSONArray(key) ?: return emptySet()
                return (0 until a.length()).map { a.getString(it).trim().lowercase() }.filter { it.isNotEmpty() }.toSet()
            }
            val w = o.optJSONArray("windows")
            val windows = if (w == null) emptyList() else (0 until w.length()).map {
                val x = w.getJSONObject(it)
                longArrayOf(x.getLong("s"), x.optLong("e", -1L))
            }
            if (windows.isEmpty()) return null
            Session(
                windows, o.optLong("pausedUntil", 0L), set("domains"), set("allow"), set("packages"),
                o.optBoolean("games"), o.optBoolean("alarm", true),
            )
        } catch (_: Exception) {
            null
        }
    }

    fun ensureLoaded(c: Context) {
        if (loaded) return
        session = parse(prefs(c).getString(KEY_SESSION, null))
        loaded = true
    }

    /** null = sin sesión. */
    fun save(c: Context, json: String?) {
        val s = parse(json)
        prefs(c).edit().apply { if (s == null) remove(KEY_SESSION) else putString(KEY_SESSION, json) }.apply()
        session = s
        loaded = true
        refresh(c)
    }

    fun state(now: Long = System.currentTimeMillis()): State {
        val s = session ?: return State(Kind.NONE)
        if (s.pausedUntil > now) return State(Kind.PAUSED, s.pausedUntil)
        for (w in s.windows) {
            if (now >= w[0] && (w[1] < 0 || now < w[1])) return State(Kind.ACTIVE, w[1])
        }
        val next = s.windows.filter { it[0] > now }.minOfOrNull { it[0] }
        return if (next != null) State(Kind.BREAK, next) else State(Kind.DONE)
    }

    fun isBlocking(c: Context): Boolean {
        ensureLoaded(c)
        return state().kind == Kind.ACTIVE
    }

    private fun allowed(s: Session, host: String) = s.allow.any { host == it || host.endsWith(".$it") }

    /**
     * DNS: dominio de la sesión o subdominio. Los que tienen una excepción dentro
     * (youtube.com con music.youtube.com) no se cortan por DNS, porque la excepción
     * los necesita: esos se frenan en el navegador con [blocksUrl] y en la app.
     */
    fun blocksDomain(c: Context, raw: String): Boolean {
        ensureLoaded(c)
        val s = session ?: return false
        if (state().kind != Kind.ACTIVE) return false
        val host = raw.lowercase().trimEnd('.')
        if (allowed(s, host)) return false
        var cur = host
        while (true) {
            if (cur in s.domains) return s.allow.none { it.endsWith(".$cur") }
            val dot = cur.indexOf('.')
            if (dot < 0) return false
            cur = cur.substring(dot + 1)
        }
    }

    /** Texto de la barra de direcciones del navegador. */
    fun blocksUrl(c: Context, text: String): Boolean {
        ensureLoaded(c)
        val s = session ?: return false
        if (state().kind != Kind.ACTIVE) return false
        val t = text.trim().lowercase()
        if (t.isEmpty() || t.contains(' ')) return false // es una búsqueda, no una dirección
        val host = t.substringAfter("://").substringBefore('/').substringBefore('?').substringBefore(':')
        if (!host.contains('.') || allowed(s, host)) return false
        var cur = host
        while (true) {
            if (cur in s.domains) return true
            val dot = cur.indexOf('.')
            if (dot < 0) return false
            cur = cur.substring(dot + 1)
        }
    }

    fun blocksPackage(c: Context, pkg: String): Boolean {
        ensureLoaded(c)
        val s = session ?: return false
        if (pkg == c.packageName || pkg in NEVER) return false
        if (state().kind != Kind.ACTIVE) return false
        return pkg.lowercase() in s.packages || (s.games && isGame(c, pkg))
    }

    private fun isGame(c: Context, pkg: String): Boolean = gameCache.getOrPut(pkg) {
        try {
            val info = c.packageManager.getApplicationInfo(pkg, 0)
            if (Build.VERSION.SDK_INT >= 26) {
                info.category == ApplicationInfo.CATEGORY_GAME
            } else {
                @Suppress("DEPRECATION")
                (info.flags and ApplicationInfo.FLAG_IS_GAME) != 0
            }
        } catch (_: Exception) {
            false
        }
    }

    fun untilText(): String? {
        val st = state()
        if (st.kind != Kind.ACTIVE || st.until < 0) return null
        return SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(st.until))
    }

    /** Actualiza la notificación y programa la próxima revisión. */
    fun refresh(c: Context) {
        ensureLoaded(c)
        val now = System.currentTimeMillis()
        val st = state(now)
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(
            c, 7300, Intent(c, FocusModeReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        am.cancel(pi)
        val last = prefs(c).getString(KEY_LAST, Kind.NONE.name)
        prefs(c).edit().putString(KEY_LAST, st.kind.name).apply()

        if (st.kind == Kind.NONE || st.kind == Kind.DONE) {
            nm.cancel(NOTIF_ID)
            if (st.kind == Kind.DONE) {
                val alarm = session?.alarm ?: true
                prefs(c).edit().remove(KEY_SESSION).apply()
                session = null
                if (last == Kind.ACTIVE.name || last == Kind.BREAK.name) {
                    if (alarm) {
                        postAlarm(c, nm)
                    } else {
                        post(c, nm, DONE_ID, "✅ Terminaste tu sesión de concentración", "Buen trabajo. Las apps y sitios vuelven a estar disponibles.", alert = true, ongoing = false)
                    }
                }
            }
            return
        }

        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Modo concentración", NotificationManager.IMPORTANCE_DEFAULT))
        }
        val time = SimpleDateFormat("HH:mm", Locale.getDefault())
        val countdown = st.until > now && !(st.kind == Kind.PAUSED && st.until - now > OPEN_PAUSE_MS)
        val (title, text) = when (st.kind) {
            Kind.ACTIVE -> "🎯 Concentración" to
                if (st.until < 0) "Distracciones bloqueadas. Toca para terminar cuando quieras."
                else "Distracciones bloqueadas hasta las ${time.format(Date(st.until))}."
            Kind.BREAK -> "☕ Descanso" to "Vuelves a concentrarte a las ${time.format(Date(st.until))}."
            else -> "⏸ Sesión en pausa" to
                if (countdown) "Se reanuda a las ${time.format(Date(st.until))}." else "Toca para reanudar tu sesión."
        }
        post(c, nm, NOTIF_ID, title, text, alert = last != st.kind.name && last != Kind.NONE.name, ongoing = true, countdownTo = if (countdown) st.until else 0L)

        val next = if (st.until > now) st.until else 0L
        if (next > 0) {
            if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next + 500, pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next + 500, pi)
            }
        }
    }

    /** Fin de la sesión: sonido de alarma repetido hasta tocar "Detener" (máximo 1 min). */
    private fun postAlarm(c: Context, nm: NotificationManager) {
        val sound = alarmSound(c)
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val channelId = alarmChannel(c, nm, sound, attrs)
        val open = PendingIntent.getActivity(
            c, 7302,
            Intent(c, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ACTION, "focus")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getBroadcast(
            c, 7303,
            Intent(c, FocusModeReceiver::class.java).setAction(ACTION_STOP_ALARM),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, channelId) else {
            @Suppress("DEPRECATION")
            Notification.Builder(c).setSound(sound, attrs).setPriority(Notification.PRIORITY_HIGH)
        }
        b.setContentTitle("⏰ ¡Se acabó el tiempo!")
            .setContentText("Terminaste tu sesión de concentración. Buen trabajo.")
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setCategory(Notification.CATEGORY_ALARM)
            .setContentIntent(open)
            .setDeleteIntent(stop)
            .setAutoCancel(true)
            .addAction(
                Notification.Action.Builder(
                    android.graphics.drawable.Icon.createWithResource(c, android.R.drawable.ic_lock_idle_alarm),
                    "Detener",
                    stop,
                ).build(),
            )
        if (Build.VERSION.SDK_INT >= 26) b.setTimeoutAfter(ALARM_TIMEOUT_MS)
        val n = b.build()
        n.flags = n.flags or Notification.FLAG_INSISTENT // repite el sonido hasta detenerla
        try {
            nm.notify(DONE_ID, n)
        } catch (_: SecurityException) {
        }
    }

    /**
     * La app cerró la sesión al llegar la hora (está abierta). Si la alarma de
     * aquí ya la cerró antes, no se repite el aviso.
     */
    fun complete(c: Context, alarm: Boolean) {
        ensureLoaded(c)
        val last = prefs(c).getString(KEY_LAST, Kind.NONE.name)
        if (session == null && last != Kind.ACTIVE.name && last != Kind.BREAK.name) return
        prefs(c).edit().remove(KEY_SESSION).putString(KEY_LAST, Kind.DONE.name).apply()
        session = null
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(NOTIF_ID)
        if (alarm) {
            postAlarm(c, nm)
        } else {
            post(c, nm, DONE_ID, "✅ Terminaste tu sesión de concentración", "Buen trabajo. Las apps y sitios vuelven a estar disponibles.", alert = true, ongoing = false)
        }
    }

    fun stopAlarm(c: Context) {
        (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(DONE_ID)
    }

    private fun post(
        c: Context, nm: NotificationManager, id: Int, title: String, text: String,
        alert: Boolean, ongoing: Boolean, countdownTo: Long = 0L,
    ) {
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Modo concentración", NotificationManager.IMPORTANCE_DEFAULT))
        }
        val open = PendingIntent.getActivity(
            c, 7301,
            Intent(c, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ACTION, "focus")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else {
            @Suppress("DEPRECATION")
            Notification.Builder(c)
        }
        b.setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentIntent(open)
            .setOngoing(ongoing)
            .setAutoCancel(!ongoing)
            .setOnlyAlertOnce(!alert)
        if (countdownTo > 0) {
            b.setShowWhen(true).setWhen(countdownTo).setUsesChronometer(true)
            if (Build.VERSION.SDK_INT >= 24) b.setChronometerCountDown(true)
        }
        try {
            nm.notify(id, b.build())
        } catch (_: SecurityException) {
            // Sin permiso de notificaciones: la sesión sigue visible en la app.
        }
    }
}

class FocusModeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == FocusMode.ACTION_STOP_ALARM) {
            FocusMode.stopAlarm(context)
            return
        }
        FocusMode.refresh(context)
    }
}
