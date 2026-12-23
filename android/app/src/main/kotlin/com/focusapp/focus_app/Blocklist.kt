package com.focusapp.focus_app

import android.content.Context

/**
 * Lista local de bloqueo. Es la primera capa: lo que no esté aquí se resuelve
 * con un DNS familiar (CleanBrowsing / Cloudflare 1.1.1.3), que bloquea
 * millones de dominios adultos adicionales.
 */
object Blocklist {
    private const val KEY_CUSTOM = "custom_domains"

    /** Si el dominio contiene cualquiera de estas cadenas, se bloquea. */
    private val keywords = listOf(
        "porn", "xxx", "xvideo", "xnxx", "xhamster", "redtube", "youporn",
        "hentai", "nsfw", "onlyfans", "fansly", "brazzers", "chaturbate",
        "stripchat", "bongacams", "camsoda", "livejasmin", "rule34",
        "spankbang", "erome", "motherless", "fapello", "camgirl", "nudes",
        "milf", "redgifs", "faphouse", "thothub",
    )

    /** Dominios concretos (se bloquean también todos sus subdominios). */
    private val domains = setOf(
        "beeg.com", "tube8.com", "youjizz.com", "drtuber.com", "tnaflix.com",
        "thumbzilla.com", "manyvids.com", "clips4sale.com", "cam4.com",
        "myfreecams.com", "imlive.com", "flirt4free.com", "f95zone.to",
        "coomer.su", "coomer.party", "simpcity.su", "8muses.com",
        "luscious.net", "hanime.tv", "literotica.com", "slutload.com",
        "imagefap.com", "heavy-r.com", "efukt.com", "realitykings.com",
        "bangbros.com", "naughtyamerica.com", "mofos.com", "fakehub.com",
        "vixen.com", "blacked.com", "tushy.com", "playboy.com",
        "adultfriendfinder.com", "sxyprn.com", "hclips.com", "hdzog.com",
        "upornia.com", "vjav.com", "javhd.com", "jable.tv", "missav.com",
        "missav.ws", "noodlemagazine.com", "hqporner.com", "ixxx.com",
        "txxx.com", "sunporno.com", "nhentai.net", "e-hentai.org",
        "exhentai.org", "gelbooru.com", "danbooru.donmai.us",
    )

    /**
     * Servidores de "DNS seguro" (DoH/DoT) que los navegadores usan para
     * saltarse el DNS del sistema. Al bloquearlos, el navegador vuelve a
     * usar nuestro filtro. "use-application-dns.net" desactiva el DoH de Firefox.
     */
    private val bypassDomains = setOf(
        "use-application-dns.net", "dns.google", "dns.google.com",
        "cloudflare-dns.com", "mozilla.cloudflare-dns.com",
        "chrome.cloudflare-dns.com", "one.one.one.one", "1dot1dot1dot1.cloudflare-dns.com",
        "doh.opendns.com", "dns.quad9.net", "dns9.quad9.net", "dns10.quad9.net",
        "dns11.quad9.net", "dns.nextdns.io", "dns.adguard.com",
        "dns.adguard-dns.com", "unfiltered.adguard-dns.com", "doh.dns.sb",
        "dns.sb", "doh.mullvad.net", "dns.mullvad.net", "dns.controld.com",
        "freedns.controld.com", "doh.libredns.gr", "dns.alidns.com",
    )

    @Volatile
    private var custom: Set<String> = emptySet()

    fun load(context: Context) {
        custom = prefs(context).getStringSet(KEY_CUSTOM, emptySet())?.toSet() ?: emptySet()
    }

    fun saveCustom(context: Context, list: List<String>) {
        val set = list.map { it.trim().lowercase() }.filter { it.isNotEmpty() }.toSet()
        prefs(context).edit().putStringSet(KEY_CUSTOM, set).apply()
        custom = set
    }

    enum class Reason {
        /** Contenido explícito (lista o palabra clave). */
        EXPLICIT,

        /** Sitio añadido por el usuario. */
        CUSTOM,

        /** Servidor DNS seguro: se bloquea para evitar saltarse el filtro, pero no cuenta como bloqueo. */
        BYPASS,
    }

    /** Devuelve el motivo de bloqueo, o null si el dominio está permitido. */
    fun check(rawDomain: String): Reason? {
        val domain = rawDomain.lowercase().trimEnd('.')
        if (domain.isEmpty()) return null

        // Comprueba el dominio y cada dominio padre: a.b.example.com -> b.example.com -> example.com
        var current = domain
        while (true) {
            if (current in custom) return Reason.CUSTOM
            if (current in domains) return Reason.EXPLICIT
            if (current in bypassDomains) return Reason.BYPASS
            val dot = current.indexOf('.')
            if (dot < 0) break
            current = current.substring(dot + 1)
        }
        return if (keywords.any { domain.contains(it) }) Reason.EXPLICIT else null
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
}
