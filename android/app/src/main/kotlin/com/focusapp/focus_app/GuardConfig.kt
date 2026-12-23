package com.focusapp.focus_app

import android.content.Context
import java.text.Normalizer
import java.util.Calendar

/** Configuración del escudo avanzado, sincronizada desde Flutter. */
object GuardConfig {
    private const val KEY_KEYWORDS = "guard_keywords"
    private const val KEY_APPS = "guard_apps" // StringSet con "paquete|modo"
    private const val KEY_NIGHT_START = "guard_night_start"
    private const val KEY_NIGHT_END = "guard_night_end"
    private const val KEY_OPEN_FROM = "guard_open_from"
    private const val KEY_OPEN_UNTIL = "guard_open_until"

    const val MODE_ALWAYS = "always"
    const val MODE_NIGHT = "night"

    @Volatile var keywords: List<String> = emptyList()
        private set
    @Volatile var apps: Map<String, String> = emptyMap()
        private set
    @Volatile var nightStart = 23 * 60
        private set
    @Volatile var nightEnd = 6 * 60
        private set
    @Volatile private var openFrom = 0L
    @Volatile private var openUntil = 0L
    @Volatile private var loaded = false

    fun ensureLoaded(context: Context) {
        if (!loaded) load(context)
    }

    private fun load(context: Context) {
        val p = prefs(context)
        keywords = p.getStringSet(KEY_KEYWORDS, emptySet())?.toList() ?: emptyList()
        apps = (p.getStringSet(KEY_APPS, emptySet()) ?: emptySet()).mapNotNull {
            val parts = it.split('|')
            if (parts.size == 2) parts[0] to parts[1] else null
        }.toMap()
        nightStart = p.getInt(KEY_NIGHT_START, 23 * 60)
        nightEnd = p.getInt(KEY_NIGHT_END, 6 * 60)
        openFrom = p.getLong(KEY_OPEN_FROM, 0L)
        openUntil = p.getLong(KEY_OPEN_UNTIL, 0L)
        loaded = true
    }

    fun save(
        context: Context,
        keywords: List<String>,
        apps: Map<String, String>,
        nightStart: Int,
        nightEnd: Int,
        openFrom: Long,
        openUntil: Long,
    ) {
        prefs(context).edit()
            .putStringSet(KEY_KEYWORDS, keywords.toSet())
            .putStringSet(KEY_APPS, apps.map { "${it.key}|${it.value}" }.toSet())
            .putInt(KEY_NIGHT_START, nightStart)
            .putInt(KEY_NIGHT_END, nightEnd)
            .putLong(KEY_OPEN_FROM, openFrom)
            .putLong(KEY_OPEN_UNTIL, openUntil)
            .apply()
        this.keywords = keywords
        this.apps = apps
        this.nightStart = nightStart
        this.nightEnd = nightEnd
        this.openFrom = openFrom
        this.openUntil = openUntil
        loaded = true
    }

    fun isNight(): Boolean {
        val c = Calendar.getInstance()
        val m = c.get(Calendar.HOUR_OF_DAY) * 60 + c.get(Calendar.MINUTE)
        return if (nightStart <= nightEnd) m in nightStart until nightEnd else m >= nightStart || m < nightEnd
    }

    /** Modo con el que está bloqueada la app ahora mismo, o null si está permitida. */
    fun blockedMode(pkg: String): String? {
        val mode = apps[pkg] ?: return null
        return when (mode) {
            MODE_ALWAYS -> mode
            MODE_NIGHT -> if (isNight()) mode else null
            else -> null
        }
    }

    /** true durante la ventana en la que la espera de 45 min ya terminó y se puede desactivar. */
    fun settingsUnlocked(): Boolean {
        val now = System.currentTimeMillis()
        return openFrom in 1..now && now <= openUntil
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
}

/** Detección de términos explícitos en texto escrito o en la barra de direcciones. */
object KeywordMatcher {
    /** Cadenas que se bloquean aunque formen parte de otra palabra (marcas, sitios). */
    private val substrings = listOf(
        "porn", "xxx", "xvideo", "xnxx", "xhamster", "redtube", "youporn", "hentai",
        "nsfw", "onlyfans", "fansly", "brazzers", "chaturbate", "stripchat", "rule34",
        "spankbang", "camgirl", "nudes",
    )

    /** Palabras completas (no bloquean palabras que sólo las contienen). */
    private val words = listOf(
        "porno", "nopor", "desnuda", "desnudas", "desnudo", "desnudos", "encuerada",
        "encueradas", "tetas", "nude", "naked", "milf", "sexo explicito", "videos xxx",
        "sex video", "sex videos",
    )

    private val wordRegex = Regex("\\b(" + words.joinToString("|") { Regex.escape(it) } + ")\\b")
    private val accents = Regex("\\p{Mn}+")

    fun normalize(s: String): String =
        accents.replace(Normalizer.normalize(s.lowercase(), Normalizer.Form.NFD), "")

    @Volatile private var customSource: List<String> = emptyList()
    @Volatile private var customRegex: Regex? = null

    /** Las palabras del usuario se comparan como palabra o frase completa. */
    private fun customRegexFor(custom: List<String>): Regex? {
        if (custom !== customSource) {
            val terms = custom.map { normalize(it.trim()) }.filter { it.isNotEmpty() }
            customRegex = if (terms.isEmpty()) null
            else Regex("(?<![\\p{L}\\p{N}])(" + terms.joinToString("|") { Regex.escape(it) } + ")(?![\\p{L}\\p{N}])")
            customSource = custom
        }
        return customRegex
    }

    fun matches(text: String, custom: List<String>): Boolean {
        val t = normalize(text)
        if (t.length < 3) return false
        if (substrings.any { t.contains(it) }) return true
        if (wordRegex.containsMatchIn(t)) return true
        return customRegexFor(custom)?.containsMatchIn(t) ?: false
    }
}
