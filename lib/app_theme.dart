import 'package:flutter/material.dart';

class AppTheme {
  static const Color background    = Color(0xFF0F1923);
  static const Color surface       = Color(0xFF1A2535);
  static const Color surfaceLight  = Color(0xFF243044);
  static const Color accent        = Color(0xFF4ECDC4);
  static const Color accentWarm    = Color(0xFFFFE66D);
  static const Color accentOrange  = Color(0xFFFF6B6B);
  static const Color textPrimary   = Color(0xFFEEF2FF);
  static const Color textSecondary = Color(0xFF8B9EC8);
  static const Color cardBorder    = Color(0xFF2A3A52);

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFF1A2E4A), Color(0xFF0F1923)],
  );
  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFF4ECDC4), Color(0xFF2BAE8E)],
  );
  static const LinearGradient warmGradient = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFFFFE66D), Color(0xFFFFB347)],
  );
  static const LinearGradient dangerGradient = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFFFF6B6B), Color(0xFFEE0979)],
  );
}
