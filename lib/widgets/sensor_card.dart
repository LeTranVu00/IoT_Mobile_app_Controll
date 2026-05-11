import 'package:flutter/material.dart';
import '../app_theme.dart';

const _lightSurface      = Color(0xFFFFFFFF);
const _lightBorder       = Color(0xFFDDE3EE);
const _lightTextPrimary  = Color(0xFF1A2535);
const _lightTextSecondary = Color(0xFF6B7FA8);

class SensorCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool isAlert;
  final bool isDarkMode;

  const SensorCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.isAlert = false,
    this.isDarkMode = true,
  });

  @override
  Widget build(BuildContext context) {
    final cardBg = isAlert
        ? AppTheme.dangerGradient.colors.first.withOpacity(0.15)
        : (isDarkMode ? AppTheme.surface : _lightSurface);
    final borderColor = isAlert
        ? AppTheme.accentOrange.withOpacity(0.6)
        : (isDarkMode ? AppTheme.cardBorder : _lightBorder);
    final shadowColor = isAlert
        ? AppTheme.accentOrange.withOpacity(0.2)
        : Colors.black.withOpacity(isDarkMode ? 0.3 : 0.08);
    final titleColor = isDarkMode ? AppTheme.textSecondary : _lightTextSecondary;
    final valueColor = isAlert ? AppTheme.accentOrange : (isDarkMode ? AppTheme.textPrimary : _lightTextPrimary);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: isAlert ? 1.5 : 1),
        boxShadow: [BoxShadow(color: shadowColor, blurRadius: isAlert ? 15 : 8, offset: const Offset(0, 4))],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Container(
            width: 52, height: 52,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [color.withOpacity(0.3), color.withOpacity(0.1)]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withOpacity(0.4), width: 1),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: titleColor, letterSpacing: 0.5)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: valueColor)),
          ])),
          if (isAlert)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(gradient: AppTheme.dangerGradient, borderRadius: BorderRadius.circular(20)),
              child: const Text('ALERT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 1)),
            ),
        ]),
      ),
    );
  }
}
