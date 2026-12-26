package com.focusapp.focus_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock

/**
 * Algunos fabricantes (Infinix, Tecno, Xiaomi, Oppo…) cierran las apps en segundo
 * plano aunque tengan una VPN activa, y no dejan que Android las reabra. Si la
 * protección debería estar encendida y la VPN no está funcionando, se vuelve a
 * encender:
 *  - con una alarma exacta cada [INTERVAL_MS] (desde una alarma exacta Android
 *    permite iniciar el servicio aunque Focus esté en segundo plano);
 *  - desde el escudo de accesibilidad, que el sistema mantiene vivo.
 * Si se perdió el permiso de VPN (otra VPN tomó el control), solo se avisa.
 */
object VpnWatchdog {
    private const val INTERVAL_MS = 10 * 60 * 1000L
    private const val PREFS = "focus_watchdog"
    private const val KEY_RESTARTS = "restarts"
    private const val KEY_LAST_RESTART = "last_restart"
    private const val CHANNEL = "focus_alert"
    private const val NOTIF_ID = 1005

    @Volatile private var lastCheck = 0L

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun schedule(c: Context) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(
            c, 7400, Intent(c, VpnWatchdogReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        am.cancel(pi)
        val enabled = c.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
            .getBoolean(BlockerVpnService.KEY_ENABLED, false)
        if (!enabled) return
        val at = System.currentTimeMillis() + INTERVAL_MS
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }

    /** [throttle]: desde el escudo, como mucho una vez cada 30 s. */
    fun check(c: Context, throttle: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (throttle && now - lastCheck < 30_000L) return
        lastCheck = now

        val enabled = c.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
            .getBoolean(BlockerVpnService.KEY_ENABLED, false)
        if (!enabled || BlockerVpnService.isRunning) return

        val consent = try {
            VpnService.prepare(c) == null
        } catch (_: Exception) {
            false
        }
        if (!consent) {
            notifyOff(c)
            return
        }
        try {
            BlockerVpnService.start(c)
            prefs(c).edit()
                .putInt(KEY_RESTARTS, prefs(c).getInt(KEY_RESTARTS, 0) + 1)
                .putLong(KEY_LAST_RESTART, System.currentTimeMillis())
                .apply()
        } catch (_: Exception) {
            // Android no dejó iniciarlo desde segundo plano: se avisa para hacerlo con un toque.
            notifyOff(c)
        }
    }

    /** Veces que Focus tuvo que volver a encender la VPN (el teléfono la había cerrado). */
    fun restarts(c: Context) = prefs(c).getInt(KEY_RESTARTS, 0)

    fun isIgnoringBattery(c: Context): Boolean {
        val pm = c.getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(c.packageName)
    }

    private fun notifyOff(c: Context) {
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Alertas de protección", NotificationManager.IMPORTANCE_HIGH))
        }
        val open = PendingIntent.getActivity(
            c, 7401,
            Intent(c, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ACTION, "protection")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else {
            @Suppress("DEPRECATION")
            Notification.Builder(c)
        }
        try {
            nm.notify(
                NOTIF_ID,
                b.setContentTitle("La protección se apagó")
                    .setContentText("El teléfono cerró Focus. Toca para volver a activarla.")
                    .setSmallIcon(android.R.drawable.ic_lock_lock)
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .setOnlyAlertOnce(true)
                    .build(),
            )
        } catch (_: SecurityException) {
        }
    }
}

class VpnWatchdogReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        VpnWatchdog.check(context)
        VpnWatchdog.schedule(context)
    }
}
