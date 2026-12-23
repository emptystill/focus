String two(int n) => n.toString().padLeft(2, '0');

String formatDate(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';

String formatDateTime(DateTime d) => '${formatDate(d)} ${two(d.hour)}:${two(d.minute)}';

/// 45:00, 1:02:03…
String formatCountdown(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

String daysLabel(int days) => days == 1 ? '1 día' : '$days días';

/// 1380 -> "23:00"
String formatMinutes(int minutes) => '${two(minutes ~/ 60)}:${two(minutes % 60)}';
