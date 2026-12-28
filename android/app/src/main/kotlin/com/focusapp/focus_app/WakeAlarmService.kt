package com.focusapp.focus_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator

/**
 * Hace sonar el despertador hasta que escaneas tu QR (o confirmas que sigues
 * despierto). Sin botón de posponer: el volumen de alarma se mantiene al máximo
 * y la notificación abre la pantalla de la alarma encima del bloqueo.
 */
class WakeAlarmService : Service() {

    companion object {
        private const val CHANNEL = "sleep_alarm"
        private const val NOTIF_ID = 6003
        private const val EXTRA_KIND = "kind"

        @Volatile var running = false
            private set

        fun start(c: Context, kind: String) {
            val i = Intent(c, WakeAlarmService::class.java).putExtra(EXTRA_KIND, kind)
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i) else c.startService(i)
            } catch (_: Exception) {
            }
        }

        fun stop(c: Context) {
            c.stopService(Intent(c, WakeAlarmService::class.java))
        }
    }

    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var savedVolume = -1
    private val handler = Handler(Looper.getMainLooper())
    private var kind = SleepMode.KIND_WAKE

    private val keepLoud = object : Runnable {
        override fun run() {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val max = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
            if (am.getStreamVolume(AudioManager.STREAM_ALARM) < max) {
                try {
                    am.setStreamVolume(AudioManager.STREAM_ALARM, max, 0)
                } catch (_: Exception) {
                }
            }
            handler.postDelayed(this, 2000)
        }
    }

    private val timeout = Runnable {
        SleepMode.finishRing(this, missed = true)
        stopSelf()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        kind = intent?.getStringExtra(EXTRA_KIND) ?: SleepMode.ringKind(this) ?: SleepMode.KIND_WAKE
        val n = notification()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, n)
        }
        running = true
        if (player == null) startSound()
        handler.removeCallbacks(timeout)
        handler.postDelayed(timeout, SleepMode.RING_MAX_MS)
        // Abre la pantalla de la alarma (también encima del bloqueo).
        try {
            startActivity(
                Intent(this, MainActivity::class.java)
                    .putExtra(MainActivity.EXTRA_ACTION, "wake")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT),
            )
        } catch (_: Exception) {
            // Sin permiso para abrirse desde segundo plano: la notificación a pantalla completa lo hace.
        }
        return START_STICKY
    }

    private fun startSound() {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        savedVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
        handler.post(keepLoud)
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        try {
            player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                setDataSource(this@WakeAlarmService, uri)
                isLooping = true
                prepare()
                start()
            }
        } catch (_: Exception) {
            player = null
        }
        @Suppress("DEPRECATION")
        vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        val pattern = longArrayOf(0, 800, 600)
        try {
            if (Build.VERSION.SDK_INT >= 26) vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0))
            else @Suppress("DEPRECATION") vibrator?.vibrate(pattern, 0)
        } catch (_: Exception) {
        }
    }

    private fun notification(): Notification {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Despertador", NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(null, null) // el sonido lo pone el servicio
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                },
            )
        }
        val open = SleepMode.openIntent(this, "wake", 7410)
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_MAX)
        }
        val (title, text) = if (kind == SleepMode.KIND_CHECK) {
            "⏰ ¿Sigues despierto?" to "Toca \"Estoy despierto\" para apagarla."
        } else {
            "⏰ ¡Hora de levantarte!" to "Escanea tu código QR para apagar la alarma."
        }
        return b.setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .setFullScreenIntent(open, true)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        running = false
        handler.removeCallbacksAndMessages(null)
        try {
            player?.stop()
            player?.release()
        } catch (_: Exception) {
        }
        player = null
        try {
            vibrator?.cancel()
        } catch (_: Exception) {
        }
        if (savedVolume >= 0) {
            try {
                (getSystemService(Context.AUDIO_SERVICE) as AudioManager).setStreamVolume(AudioManager.STREAM_ALARM, savedVolume, 0)
            } catch (_: Exception) {
            }
        }
        // Si se cerró sin apagarla (p. ej. el sistema), vuelve a sonar.
        if (SleepMode.ringKind(this) != null) {
            SleepMode.refresh(applicationContext)
        }
        super.onDestroy()
    }
}
