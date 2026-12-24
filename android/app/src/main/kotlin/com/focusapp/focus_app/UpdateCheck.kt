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
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * Aviso de versión nueva. Cada ~12 h (alarma inexacta, sin gastar batería)
 * consulta la API pública de GitHub y, si hay una versión más nueva que la
 * instalada, muestra una notificación una sola vez por versión.
 * No se envía ningún dato de la persona.
 */
object UpdateCheck {
    private const val PREFS = "focus_update"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_NOTIFIED = "notified"
    private const val CHANNEL = "focus_updates"
    private const val NOTIF_ID = 4001
    private const val API = "https://api.github.com/repos/emptystill/focus/releases/latest"

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** La app lo llama al abrirse y al cambiar el ajuste "buscar automáticamente". */
    fun setEnabled(c: Context, enabled: Boolean) {
        prefs(c).edit().putBoolean(KEY_ENABLED, enabled).apply()
        schedule(c)
    }

    fun schedule(c: Context) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(
            c,
            4001,
            Intent(c, UpdateCheckReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        am.cancel(pi)
        if (!prefs(c).getBoolean(KEY_ENABLED, true)) return
        am.setInexactRepeating(
            AlarmManager.RTC,
            System.currentTimeMillis() + AlarmManager.INTERVAL_HOUR,
            AlarmManager.INTERVAL_HALF_DAY,
            pi,
        )
    }

    /** "0.10.0" > "0.9.3". */
    fun isNewer(a: String, b: String): Boolean {
        fun parse(v: String) = v.removePrefix("v").substringBefore('+').split('.').map { it.toIntOrNull() ?: 0 }
        val x = parse(a)
        val y = parse(b)
        for (i in 0 until 3) {
            val xi = x.getOrElse(i) { 0 }
            val yi = y.getOrElse(i) { 0 }
            if (xi != yi) return xi > yi
        }
        return false
    }

    /** Se ejecuta en un hilo aparte (hace una petición de red). */
    fun run(c: Context) {
        if (!prefs(c).getBoolean(KEY_ENABLED, true)) return
        val latest = try {
            val conn = URL(API).openConnection() as HttpURLConnection
            conn.connectTimeout = 15_000
            conn.readTimeout = 20_000
            conn.setRequestProperty("User-Agent", "Focus-App")
            conn.setRequestProperty("Accept", "application/vnd.github+json")
            try {
                if (conn.responseCode != 200) return
                JSONObject(conn.inputStream.bufferedReader().use { it.readText() }).optString("tag_name")
            } finally {
                conn.disconnect()
            }
        } catch (_: Exception) {
            return // sin conexión: se intenta en la próxima alarma
        }
        if (latest.isNullOrBlank()) return
        val installed = try {
            c.packageManager.getPackageInfo(c.packageName, 0).versionName ?: return
        } catch (_: Exception) {
            return
        }
        val version = latest.removePrefix("v")
        if (!isNewer(version, installed)) return
        if (prefs(c).getString(KEY_NOTIFIED, "") == version) return
        prefs(c).edit().putString(KEY_NOTIFIED, version).apply()
        notify(c, version)
    }

    private fun notify(c: Context, version: String) {
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Actualizaciones", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        val open = PendingIntent.getActivity(
            c,
            NOTIF_ID,
            Intent(c, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ACTION, "update")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(c, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(c)
        }
        nm.notify(
            NOTIF_ID,
            builder
                .setContentTitle("⬆️ Nueva versión de Focus")
                .setContentText("La versión $version ya está disponible. Toca para actualizar.")
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }
}

class UpdateCheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        Thread {
            try {
                UpdateCheck.run(context.applicationContext)
            } finally {
                pending.finish()
            }
        }.start()
    }
}
