import 'dart:math';

/// Frases motivacionales. Se muestra una "frase del día" y otras al azar en
/// el modo SOS y durante la espera para desactivar.
const List<String> kQuotes = [
  'Cada día que eliges tu libertad, te vuelves un poco más tú.',
  'Las ganas son como una ola: suben, rompen y se van. No tienes que surfearla.',
  'No estás renunciando a nada. Estás recuperando tu tiempo, tu energía y tu mente.',
  'La disciplina es recordar lo que quieres de verdad.',
  'Tu cerebro se está reconstruyendo. Cada día limpio cuenta.',
  'No necesitas ser perfecto, solo necesitas no rendirte.',
  'Lo que alimentas crece. Lo que dejas de alimentar se debilita.',
  'Diez minutos de incomodidad valen más que horas de arrepentimiento.',
  'Eres más fuerte que un impulso de cinco minutos.',
  'Nadie construye una vida que admira a base de atajos.',
  'Cuando te sientas débil, recuerda por qué empezaste.',
  'El dolor de la disciplina pesa gramos; el del arrepentimiento pesa toneladas.',
  'Hoy no se trata de “para siempre”. Se trata de hoy.',
  'La persona que quieres ser está al otro lado de esta decisión.',
  'Tu atención es tu recurso más valioso. No la regales.',
  'Cada vez que dices que no, el siguiente no es más fácil.',
  'Sal, camina, respira. El impulso no te puede seguir a todas partes.',
  'Mereces relaciones reales, no pantallas que te dejan vacío.',
  'La libertad no es hacer lo que quieres en el momento; es no ser esclavo de ello.',
  'Caer no te define. Levantarte, sí.',
  'Respira hondo. Esto pasará, y tú seguirás aquí, más fuerte.',
  'La claridad mental que buscas empieza con esta decisión.',
  'Tu yo de mañana te va a agradecer lo que hagas ahora.',
  'Un día a la vez. Una decisión a la vez.',
  'Recuperar el control es el mejor regalo que te puedes hacer.',
  'El aburrimiento y el cansancio no son órdenes. Son señales para descansar de verdad.',
  'Estás reentrenando tu cerebro para disfrutar de lo real.',
  'Ganas confianza en ti cada vez que cumples la promesa que te hiciste.',
  'Lo difícil ahora es lo que te hace libre después.',
  'Mira lo lejos que has llegado. No lo cambies por un momento.',
  'Dite a ti mismo primero lo que quieres ser; luego haz lo que tengas que hacer. — Epicteto',
  'No es que tengamos poco tiempo, es que perdemos mucho. — Séneca',
  'Una racha no es un número: es la prueba de que puedes.',
  'Haz algo con tus manos, con tu cuerpo, con alguien. El impulso odia la acción.',
  'La vergüenza no te ayuda a cambiar. La compasión y la constancia, sí.',
  'Elige la persona que serás dentro de un año.',
  'Hoy eres un día más fuerte que ayer.',
  'Tu energía merece ir a tus sueños, no a una pantalla.',
];

String quoteOfTheDay(DateTime date) {
  final dayOfYear = date.difference(DateTime(date.year)).inDays;
  return kQuotes[(dayOfYear + date.year) % kQuotes.length];
}

String randomQuote() => kQuotes[Random().nextInt(kQuotes.length)];

/// Acciones concretas para cortar el impulso.
const List<(String, String)> kUrgeActions = [
  ('🚶', 'Sal de la habitación o sal a caminar 10 minutos'),
  ('💪', 'Haz 20 flexiones o sentadillas ahora mismo'),
  ('🚿', 'Date una ducha con agua fría'),
  ('🎧', 'Pon una canción que te guste y muévete mientras suena'),
  ('💧', 'Bebe un vaso de agua despacio'),
  ('📵', 'Deja el móvil en otra habitación y cambia de actividad'),
  ('📝', 'Escribe qué sientes ahora y qué lo provocó'),
];
