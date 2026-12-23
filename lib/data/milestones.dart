/// Logros de la racha: se avisa con una notificación al cumplir cada uno.
class Milestone {
  const Milestone(this.hours, this.title, this.text);

  final int hours;
  final String title;
  final String text;

  Map<String, dynamic> toJson() => {'h': hours, 'title': title, 'text': text};
}

const List<Milestone> _base = [
  Milestone(12, '🌱 ¡12 horas!', 'Medio día sin caer. El primer paso ya está dado.'),
  Milestone(24, '🔥 ¡1 día limpio!', 'Tu primer día completo. Lo más difícil es empezar, y ya empezaste.'),
  Milestone(48, '🔥 ¡2 días!', 'Dos días seguidos. Tu cerebro empieza a notar el cambio.'),
  Milestone(72, '💪 ¡3 días!', 'Los primeros días son los más duros, y los estás superando.'),
  Milestone(96, '💪 ¡4 días!', 'Cuatro días. Sigue así: un día a la vez.'),
  Milestone(120, '💪 ¡5 días!', 'Cinco días. Ya estás construyendo un hábito nuevo.'),
  Milestone(168, '🏆 ¡1 semana!', 'Una semana entera. Date crédito: esto es real.'),
  Milestone(240, '🏆 ¡10 días!', 'Diez días. Tu energía y tu enfoque están volviendo.'),
  Milestone(336, '🏆 ¡2 semanas!', 'Dos semanas. Muchas personas nunca llegan aquí. Tú sí.'),
  Milestone(504, '🏆 ¡3 semanas!', 'Tres semanas: lo nuevo se está volviendo costumbre.'),
  Milestone(720, '🥇 ¡1 mes!', 'Un mes de libertad. Mira cuánto has avanzado.'),
  Milestone(1080, '🥇 ¡45 días!', '45 días. La claridad mental se nota, ¿verdad?'),
  Milestone(1440, '🥇 ¡2 meses!', 'Dos meses. Ya no es suerte: es quien eres ahora.'),
  Milestone(2160, '👑 ¡90 días!', 'Un hito enorme. Tu mente ha tenido tiempo de reconstruirse.'),
  Milestone(2880, '👑 ¡4 meses!', 'Cuatro meses. Sigue cuidando lo que has construido.'),
  Milestone(4320, '👑 ¡Medio año!', 'Seis meses. Inspiras más de lo que crees.'),
  Milestone(6480, '👑 ¡9 meses!', 'Nueve meses de constancia. Impresionante.'),
  Milestone(8760, '🎉 ¡1 año!', 'Un año entero. Celébralo: lo lograste día a día.'),
];

/// Todos los logros, con los aniversarios hasta 10 años.
final List<Milestone> kStreakNotices = [
  ..._base,
  for (var y = 2; y <= 10; y++)
    Milestone(8760 * y, '🎉 ¡$y años!', '$y años de libertad. Sigue siendo la persona que elegiste ser.'),
];

/// Título de los mensajes de ánimo: "🔥 3 días y 5 horas de racha".
String streakTitle(Duration d) {
  if (d.isNegative || d.inHours < 1) return '🔥 Tu racha está empezando';
  final days = d.inDays;
  final hours = d.inHours % 24;
  String h(int n) => n == 1 ? '1 hora' : '$n horas';
  if (days == 0) return '🔥 ${h(hours)} de racha';
  final dd = days == 1 ? '1 día' : '$days días';
  return hours == 0 ? '🔥 $dd de racha' : '🔥 $dd y ${h(hours)} de racha';
}
