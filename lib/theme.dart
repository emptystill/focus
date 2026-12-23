import 'package:flutter/material.dart';

const Color kSeed = Color(0xFF2EC4B6); // verde azulado: calma y crecimiento
const Color kSos = Color(0xFFFF7A45);
const Color kDanger = Color(0xFFE5484D);
const Color kSuccess = Color(0xFF3DD68C);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kSeed, brightness: Brightness.dark);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFF0D1314),
  );
}
