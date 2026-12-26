package com.focusapp.focus_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.system.Os
import android.system.OsConstants
import android.system.StructPollfd
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

/**
 * VPN local que SOLO captura el tráfico DNS. El resto del tráfico del teléfono
 * no pasa por aquí, así que no afecta velocidad ni batería de forma notable.
 *
 * Cada consulta DNS se revisa contra [Blocklist]; si está bloqueada se responde
 * NXDOMAIN, si no se reenvía a un DNS familiar que filtra contenido adulto.
 */
class BlockerVpnService : VpnService() {

    companion object {
        const val PREFS = "focus_blocker"
        const val KEY_ENABLED = "enabled"
        const val KEY_BLOCKED = "blocked_count"
        const val KEY_REVOKED = "revoked_at"

        private const val ACTION_START = "com.focusapp.focus_app.START"
        private const val ACTION_STOP = "com.focusapp.focus_app.STOP"
        private const val CHANNEL_STATUS = "focus_status"
        private const val CHANNEL_ALERT = "focus_alert"
        private const val NOTIF_STATUS = 1001
        private const val NOTIF_ALERT = 1002
        private const val NOTIF_BLOCK = 1003
        private const val BLOCK_NOTICE_INTERVAL_MS = 3 * 60 * 1000L

        private val BLOCK_MESSAGES = listOf(
            "Ese impulso va a pasar. Respira y abre el modo SOS.",
            "Elegiste estar libre. No lo cambies por unos minutos.",
            "Tu racha vale más que esto. ¿Hablamos un momento?",
            "Las ganas son una ola: sube y baja. Déjala pasar.",
            "Recuerda tu porqué. Toca para abrir el SOS.",
        )

        private const val VPN_ADDRESS = "10.111.222.1"
        private const val VPN_DNS = "10.111.222.2"

        /** CleanBrowsing Adult Filter (bloquea adulto + SafeSearch) y Cloudflare Family de respaldo. */
        private val UPSTREAMS = listOf("185.228.168.10", "185.228.169.11", "1.1.1.3", "1.0.0.3")

        @Volatile
        var isRunning = false
            private set

        private val blockedCount = AtomicLong(0)

        fun start(context: Context) {
            val intent = Intent(context, BlockerVpnService::class.java).setAction(ACTION_START)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
            else context.startService(intent)
        }

        fun stop(context: Context) {
            context.startService(Intent(context, BlockerVpnService::class.java).setAction(ACTION_STOP))
        }
    }

    private var vpnInterface: ParcelFileDescriptor? = null
    private var executor: ExecutorService? = null
    @Volatile
    private var stopping = false
    private var lastBlockNotice = 0L

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            // Parada voluntaria desde la app (tras la espera obligatoria).
            prefs().edit().putBoolean(KEY_ENABLED, false).apply()
            VpnWatchdog.schedule(this) // con la protección apagada, se cancela
            shutdown()
            stopSelf()
            return START_NOT_STICKY
        }

        // ACTION_START, reinicio del sistema (intent nulo) o "VPN siempre activa".
        startInForeground()
        prefs().edit().putBoolean(KEY_ENABLED, true).remove(KEY_REVOKED).apply()
        VpnWatchdog.schedule(this)
        if (vpnInterface == null && !startVpn()) {
            shutdown()
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    /** El usuario desconectó la VPN desde Ajustes u otra VPN tomó el control. */
    override fun onRevoke() {
        prefs().edit().putLong(KEY_REVOKED, System.currentTimeMillis()).apply()
        showRevokedAlert()
        shutdown()
        stopSelf()
    }

    override fun onDestroy() {
        shutdown()
        super.onDestroy()
    }

    private fun startVpn(): Boolean {
        Blocklist.load(this)
        blockedCount.set(prefs().getLong(KEY_BLOCKED, 0))

        val builder = Builder()
            .setSession("Focus · Protección")
            .addAddress(VPN_ADDRESS, 32)
            .addDnsServer(VPN_DNS)
            .addRoute(VPN_DNS, 32) // sólo el DNS falso entra al túnel
            .setBlocking(true)
        try {
            builder.addDisallowedApplication(packageName)
        } catch (_: Exception) {
        }

        val pfd = try {
            builder.establish()
        } catch (_: Exception) {
            null
        } ?: return false

        vpnInterface = pfd
        stopping = false
        isRunning = true
        executor = Executors.newFixedThreadPool(8)
        Thread({ readLoop(pfd) }, "focus-dns").start()
        StreakWidget.updateAll(this)
        return true
    }

    private fun readLoop(pfd: ParcelFileDescriptor) {
        val input = FileInputStream(pfd.fileDescriptor)
        val output = FileOutputStream(pfd.fileDescriptor)
        val buffer = ByteArray(32767)
        val pollFd = StructPollfd().apply {
            fd = pfd.fileDescriptor
            events = OsConstants.POLLIN.toShort()
        }
        try {
            while (!stopping) {
                // Espera hasta 1 s para poder comprobar 'stopping' con regularidad.
                if (Os.poll(arrayOf(pollFd), 1000) <= 0) continue
                val length = input.read(buffer)
                if (length < 0) break
                if (length == 0) continue
                val query = DnsPacket.parse(buffer, length) ?: continue
                try {
                    executor?.execute { handleQuery(query, output) }
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
            // Interfaz cerrada: fin normal del bucle.
        }
    }

    private fun handleQuery(query: DnsPacket.Query, output: FileOutputStream) {
        val domain = query.domain
        // Modo concentración: el sitio "no existe" mientras dura la sesión (no cuenta como bloqueo).
        val focus = domain != null && FocusMode.blocksDomain(this, domain)
        val reason = if (focus) null else domain?.let { Blocklist.check(it) }
        val response: ByteArray = (
            if (focus) {
                DnsPacket.buildNxDomain(query.payload)
            } else if (reason != null) {
                if (reason != Blocklist.Reason.BYPASS) onContentBlocked()
                DnsPacket.buildNxDomain(query.payload)
            } else {
                // Lo que bloquee el DNS familiar también cuenta y genera aviso.
                forward(query.payload)?.also { if (DnsPacket.isFilterBlock(it)) onContentBlocked() }
            }
        ) ?: return

        val packet = DnsPacket.buildResponse(query, response)
        synchronized(output) {
            try {
                output.write(packet)
            } catch (_: Exception) {
            }
        }
    }

    private fun onContentBlocked() {
        prefs().edit().putLong(KEY_BLOCKED, blockedCount.incrementAndGet()).apply()
        BlockLog.record(this)
        val now = System.currentTimeMillis()
        synchronized(this) {
            if (now - lastBlockNotice < BLOCK_NOTICE_INTERVAL_MS) return
            lastBlockNotice = now
        }
        showBlockNotice()
    }

    private fun forward(payload: ByteArray): ByteArray? {
        for (server in UPSTREAMS) {
            var socket: DatagramSocket? = null
            try {
                socket = DatagramSocket()
                protect(socket) // que esta consulta no vuelva a entrar en la VPN
                socket.soTimeout = 4000
                socket.send(DatagramPacket(payload, payload.size, InetAddress.getByName(server), 53))
                val buf = ByteArray(4096)
                val reply = DatagramPacket(buf, buf.size)
                socket.receive(reply)
                return buf.copyOf(reply.length)
            } catch (_: Exception) {
                // probar el siguiente servidor
            } finally {
                socket?.close()
            }
        }
        return null
    }

    private fun shutdown() {
        stopping = true
        isRunning = false
        try {
            vpnInterface?.close()
        } catch (_: Exception) {
        }
        vpnInterface = null
        executor?.shutdownNow()
        executor = null
        StreakWidget.updateAll(this)
        if (Build.VERSION.SDK_INT >= 24) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    // ---------- Notificaciones ----------

    private fun startInForeground() {
        createChannels()
        val notification = buildNotification(
            CHANNEL_STATUS,
            "Protección activa",
            "Focus está filtrando contenido explícito. Tú puedes.",
            ongoing = true,
        )
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIF_STATUS, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_STATUS, notification)
        }
    }

    private fun showRevokedAlert() {
        createChannels()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(
            NOTIF_ALERT,
            buildNotification(
                CHANNEL_ALERT,
                "La protección se desactivó",
                "Se apagó desde fuera de Focus. Toca para volver a activarla.",
                ongoing = false,
            ),
        )
    }

    /** Aviso en el momento del bloqueo, con acceso directo al modo SOS. */
    private fun showBlockNotice() {
        createChannels()
        val sosIntent = PendingIntent.getActivity(
            this,
            1,
            Intent(this, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ACTION, MainActivity.ACTION_SOS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val action = Notification.Action.Builder(
            android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_dialog_info),
            "Abrir SOS",
            sosIntent,
        ).build()
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, CHANNEL_ALERT)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle("Focus te protegió 🛡️")
            .setContentText(BLOCK_MESSAGES.random())
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentIntent(sosIntent)
            .addAction(action)
            .setAutoCancel(true)
            .build()
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(NOTIF_BLOCK, notification)
    }

    private fun createChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_STATUS, "Protección activa", NotificationManager.IMPORTANCE_LOW),
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ALERT, "Alertas de protección", NotificationManager.IMPORTANCE_HIGH),
        )
    }

    private fun buildNotification(channel: String, title: String, text: String, ongoing: Boolean): Notification {
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentIntent(open)
            .setOngoing(ongoing)
            .setAutoCancel(!ongoing)
            .build()
    }

    private fun prefs() = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
