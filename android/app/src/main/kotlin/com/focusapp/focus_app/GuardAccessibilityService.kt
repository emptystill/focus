package com.focusapp.focus_app

import android.accessibilityservice.AccessibilityService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Escudo avanzado. Con el permiso de accesibilidad, Focus:
 *  1. Detecta búsquedas o direcciones con términos explícitos en cualquier app.
 *  2. Bloquea las apps elegidas (siempre o en horario nocturno).
 *  3. Impide desactivar la VPN, el escudo o desinstalar Focus sin la espera de 45 min.
 *
 * No guarda ni envía nada de lo que se escribe: sólo se compara en memoria.
 */
class GuardAccessibilityService : AccessibilityService() {

    companion object {
        /** Apps del sistema donde se podría apagar o desinstalar Focus. */
        private val GUARDED_PACKAGES = setOf(
            "com.android.settings",
            "com.google.android.packageinstaller",
            "com.android.packageinstaller",
        )

        /** Textos de las pantallas/botones peligrosos (normalizados, sin acentos). */
        private val DANGEROUS_TEXTS = listOf(
            "desinstalar", "uninstall", "forzar detencion", "force stop",
            "borrar almacenamiento", "clear storage", "borrar datos", "clear data",
            "desconectar", "disconnect", "olvidar vpn", "forget vpn",
            "vpn siempre activa", "always-on vpn",
            "usar focus", "use focus", "detener focus", "stop focus",
        )

        /** Barra de direcciones de los navegadores más comunes. */
        private val BROWSER_URL_BARS = mapOf(
            "com.android.chrome" to listOf("com.android.chrome:id/url_bar", "com.android.chrome:id/search_box_text"),
            "org.mozilla.firefox" to listOf("org.mozilla.firefox:id/mozac_browser_toolbar_url_view"),
            "com.brave.browser" to listOf("com.brave.browser:id/url_bar"),
            "com.microsoft.emmx" to listOf("com.microsoft.emmx:id/url_bar"),
            "com.opera.browser" to listOf("com.opera.browser:id/url_field"),
            "com.sec.android.app.sbrowser" to listOf("com.sec.android.app.sbrowser:id/location_bar_edit_text"),
            "com.duckduckgo.mobile.android" to listOf("com.duckduckgo.mobile.android:id/omnibarTextInput"),
        )

        /** ¿Está el escudo activado en los ajustes de accesibilidad? */
        fun isEnabled(context: Context): Boolean {
            val enabled = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            ) ?: return false
            val me = ComponentName(context, GuardAccessibilityService::class.java)
            return enabled.split(':').any {
                ComponentName.unflattenFromString(it) == me
            }
        }
    }

    private var lastBlock = 0L
    private var lastScan = 0L

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        event ?: return
        val pkg = event.packageName?.toString() ?: return
        if (pkg == packageName) return

        val prefs = getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(BlockerVpnService.KEY_ENABLED, false)) return // protección apagada voluntariamente
        GuardConfig.ensureLoaded(this)

        when (event.eventType) {
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> {
                if (checkBlockedApp(pkg)) return
                checkWindow(pkg, force = true)
            }

            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> checkWindow(pkg, force = false)

            AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED -> {
                if (event.isPassword) return
                val text = event.text?.joinToString(" ") ?: return
                if (KeywordMatcher.matches(text, GuardConfig.keywords)) {
                    block("Focus detectó una búsqueda explícita y la detuvo.")
                }
            }
        }
    }

    override fun onInterrupt() {}

    private fun checkBlockedApp(pkg: String): Boolean {
        val mode = GuardConfig.blockedMode(pkg) ?: return false
        val label = appLabel(pkg)
        block(
            if (mode == GuardConfig.MODE_NIGHT) "$label está bloqueada en tu horario nocturno."
            else "$label está bloqueada por Focus.",
        )
        return true
    }

    private fun checkWindow(pkg: String, force: Boolean) {
        val isGuarded = pkg in GUARDED_PACKAGES
        val urlIds = BROWSER_URL_BARS[pkg]
        if (!isGuarded && urlIds == null) return

        // Los cambios de contenido llegan muy seguidos: revisamos como mucho cada 400 ms.
        val now = SystemClock.elapsedRealtime()
        if (!force && now - lastScan < 400) return
        lastScan = now

        val root = rootInActiveWindow ?: return

        if (urlIds != null) {
            for (id in urlIds) {
                val nodes = try {
                    root.findAccessibilityNodeInfosByViewId(id)
                } catch (_: Exception) {
                    emptyList()
                }
                for (node in nodes) {
                    val text = node.text?.toString() ?: continue
                    if (KeywordMatcher.matches(text, GuardConfig.keywords)) {
                        block("Focus detectó contenido explícito en el navegador.")
                        return
                    }
                }
            }
        }

        if (isGuarded && !GuardConfig.settingsUnlocked()) {
            val sb = StringBuilder()
            collectText(root, sb, intArrayOf(600))
            val text = KeywordMatcher.normalize(sb.toString())
            if (text.contains("focus") && DANGEROUS_TEXTS.any { text.contains(it) }) {
                block("Para desactivar o desinstalar Focus usa la espera de 45 minutos desde la app. Si es un impulso, pasará.")
            }
        }
    }

    private fun collectText(node: AccessibilityNodeInfo?, sb: StringBuilder, budget: IntArray) {
        if (node == null || budget[0] <= 0) return
        budget[0]--
        node.text?.let { sb.append(it).append(' ') }
        node.contentDescription?.let { sb.append(it).append(' ') }
        for (i in 0 until node.childCount) {
            collectText(node.getChild(i), sb, budget)
        }
    }

    /** Sale de la pantalla actual y abre Focus con un mensaje y el modo SOS. */
    private fun block(message: String) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastBlock < 1500) return
        lastBlock = now

        val prefs = getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
        prefs.edit().putLong(
            BlockerVpnService.KEY_BLOCKED,
            prefs.getLong(BlockerVpnService.KEY_BLOCKED, 0) + 1,
        ).apply()
        BlockLog.record(this)

        // "Atrás" cierra el teclado / la búsqueda en curso. No usamos "Inicio": tras pulsarlo,
        // Android impide ~5 s que otra app se abra, y el SOS no aparecería en bloqueos seguidos.
        performGlobalAction(GLOBAL_ACTION_BACK)
        try {
            // Focus se abre encima de la app, tapándola.
            startActivity(
                Intent(this, MainActivity::class.java)
                    .putExtra(MainActivity.EXTRA_ACTION, "${MainActivity.ACTION_BLOCKED_PREFIX}$message")
                    .addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP or
                            Intent.FLAG_ACTIVITY_REORDER_TO_FRONT,
                    ),
            )
        } catch (_: Exception) {
            // Si no se pudo abrir Focus, al menos sacamos al usuario de ahí.
            performGlobalAction(GLOBAL_ACTION_HOME)
        }
    }

    private fun appLabel(pkg: String): String = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
    } catch (_: Exception) {
        "Esta app"
    }
}
