/// Grupos de distracciones que el modo concentración puede bloquear (Windows y Android).
class FocusGroup {
  const FocusGroup({
    required this.id,
    required this.emoji,
    required this.title,
    required this.subtitle,
    this.domains = const [],
    this.allow = const [],
    this.apps = const {},
    this.paths = const [],
    this.pathExceptions = const [],
    this.packages = const [],
    this.games = false,
  });

  /// Android: apps que se bloquean (nombre del paquete).
  final List<String> packages;

  /// Android: bloquear también todas las apps que el teléfono marca como juego.
  final bool games;

  /// Carpetas cuyos programas se cierran (p. ej. los juegos de Steam).
  final List<String> paths;

  /// Programas de esas carpetas que no son juegos (p. ej. Wallpaper Engine).
  final List<String> pathExceptions;

  final String id;
  final String emoji;
  final String title;
  final String subtitle;

  /// Sitios bloqueados (incluye sus subdominios en Chrome, Edge, Brave y Firefox).
  final List<String> domains;

  /// Excepciones dentro de esos sitios (p. ej. YouTube Music).
  final List<String> allow;

  /// Programas que se cierran: nombre del .exe → nombre visible.
  final Map<String, String> apps;
}

const List<FocusGroup> kFocusGroups = [
  FocusGroup(
    id: 'social',
    emoji: '📱',
    title: 'Redes sociales',
    subtitle: 'Instagram, TikTok, Facebook, X, Reddit, Pinterest…',
    domains: [
      'instagram.com', 'tiktok.com', 'facebook.com', 'x.com', 'twitter.com', 'reddit.com',
      'threads.net', 'pinterest.com', 'snapchat.com', 'tumblr.com', 'bsky.app',
    ],
    packages: [
      'com.instagram.android', 'com.instagram.barcelona', 'com.zhiliaoapp.musically', 'com.ss.android.ugc.trill',
      'com.facebook.katana', 'com.facebook.lite', 'com.twitter.android', 'com.reddit.frontpage',
      'com.pinterest', 'com.snapchat.android', 'com.tumblr', 'xyz.blueskyweb.app',
    ],
  ),
  FocusGroup(
    id: 'video',
    emoji: '📺',
    title: 'YouTube y streaming',
    subtitle: 'YouTube, Netflix, Disney+, Prime Video, Twitch… (YouTube Music sigue permitido)',
    domains: [
      'youtube.com', 'youtu.be', 'netflix.com', 'disneyplus.com', 'primevideo.com', 'max.com',
      'hbomax.com', 'crunchyroll.com', 'twitch.tv', 'kick.com', 'paramountplus.com', 'vix.com',
      'pluto.tv', 'starplus.com',
    ],
    allow: ['music.youtube.com'],
    // YouTube Music (com.google.android.apps.youtube.music) no está: sigue permitido.
    packages: [
      'com.google.android.youtube', 'com.netflix.mediaclient', 'com.disney.disneyplus',
      'com.amazon.avod.thirdpartyclient', 'com.wbd.stream', 'com.hbo.hbonow', 'com.crunchyroll.crunchyroid',
      'tv.twitch.android.app', 'com.kick.mobile', 'com.cbs.app', 'com.univision.prendetv', 'tv.pluto.android',
    ],
  ),
  FocusGroup(
    id: 'games',
    emoji: '🎮',
    title: 'Juegos y chats',
    subtitle: 'Tus juegos (en el PC: Steam, Epic, Riot, Xbox…; Wallpaper Engine sigue) y Discord, WhatsApp, Telegram',
    domains: [
      'discord.com', 'web.whatsapp.com', 'web.telegram.org', 'store.steampowered.com',
      'steamcommunity.com', 'epicgames.com', 'roblox.com', 'poki.com', 'friv.com',
      'miniclip.com', 'crazygames.com', 'chess.com', 'lichess.org',
    ],
    apps: {
      'steam.exe': 'Steam',
      'epicgameslauncher.exe': 'Epic Games',
      'discord.exe': 'Discord',
      'whatsapp.exe': 'WhatsApp',
      'whatsapp.root.exe': 'WhatsApp',
      'telegram.exe': 'Telegram',
      'battle.net.exe': 'Battle.net',
      'riotclientservices.exe': 'Riot Client',
      'leagueclient.exe': 'League of Legends',
      'robloxplayerbeta.exe': 'Roblox',
      'minecraftlauncher.exe': 'Minecraft',
      'eadesktop.exe': 'EA app',
      'upc.exe': 'Ubisoft Connect',
      'galaxyclient.exe': 'GOG Galaxy',
    },
    // Los juegos son programas propios (no steam.exe): se cierran por su carpeta.
    paths: [
      r'\steamapps\common\',
      r'\epic games\',
      r'\riot games\',
      r'\xboxgames\',
      r'\gog galaxy\games\',
      r'\ubisoft game launcher\games\',
      r'\ea games\',
    ],
    pathExceptions: [
      r'\steamapps\common\wallpaper_engine\',
      r'\steamapps\common\steamworks shared\',
      r'\epic games\launcher\',
    ],
    packages: ['com.discord', 'com.whatsapp', 'com.whatsapp.w4b', 'org.telegram.messenger', 'com.roblox.client', 'com.chess'],
    games: true,
  ),
  FocusGroup(
    id: 'news',
    emoji: '🛒',
    title: 'Noticias y compras',
    subtitle: 'Mercado Libre, Amazon, Temu, Shein, sitios de noticias…',
    domains: [
      'mercadolibre.com', 'mercadolibre.com.co', 'mercadolibre.com.mx', 'mercadolibre.com.ar',
      'amazon.com', 'amazon.com.mx', 'amazon.es', 'temu.com', 'aliexpress.com', 'shein.com', 'ebay.com', 'falabella.com',
      'cnn.com', 'bbc.com', 'infobae.com', 'eltiempo.com', 'elespectador.com', 'semana.com',
      'elpais.com', 'nytimes.com', 'news.google.com',
    ],
    packages: [
      'com.mercadolibre', 'com.amazon.mShop.android.shopping', 'com.einnovation.temu', 'com.alibaba.aliexpresshd',
      'com.zzkko', 'com.ebay.mobile', 'com.google.android.apps.magazines',
    ],
  ),
];
