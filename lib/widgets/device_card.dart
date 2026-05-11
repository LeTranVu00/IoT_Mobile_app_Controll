import 'package:flutter/material.dart';
import '../app_theme.dart';

const _lightSurface       = Color(0xFFFFFFFF);
const _lightBorder        = Color(0xFFDDE3EE);
const _lightTextPrimary   = Color(0xFF1A2535);
const _lightTextSecondary = Color(0xFF6B7FA8);
const _lightSurfaceIcon   = Color(0xFFEEF2F8);

class DeviceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isOn;
  final IconData icon;
  final Color accentColor;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onTimerTap;
  final bool isDarkMode;

  const DeviceCard({
    super.key,
    required this.title,
    required this.isOn,
    required this.icon,
    required this.onToggle,
    this.onTimerTap,
    this.subtitle = '',
    this.accentColor = AppTheme.accentWarm,
    this.isDarkMode = true,
  });

  @override
  Widget build(BuildContext context) {
    final cardBg = isOn ? accentColor.withOpacity(0.12) : (isDarkMode ? AppTheme.surface : _lightSurface);
    final borderColor = isOn ? accentColor.withOpacity(0.5) : (isDarkMode ? AppTheme.cardBorder : _lightBorder);
    final shadowColor = isOn ? accentColor.withOpacity(0.2) : Colors.black.withOpacity(isDarkMode ? 0.3 : 0.08);
    final iconBg = isDarkMode ? AppTheme.surfaceLight : _lightSurfaceIcon;
    final titleColor = isOn
        ? (isDarkMode ? AppTheme.textPrimary : _lightTextPrimary)
        : (isDarkMode ? AppTheme.textSecondary : _lightTextSecondary);
    final subtitleColor = isDarkMode ? AppTheme.textSecondary : _lightTextSecondary;

    return GestureDetector(
      onTap: () => onToggle(!isOn),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: borderColor, width: 1.5),
          boxShadow: [BoxShadow(color: shadowColor, blurRadius: isOn ? 16 : 8, offset: const Offset(0, 4))],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              width: 58, height: 58,
              decoration: BoxDecoration(
                gradient: isOn ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                    colors: [accentColor, accentColor.withOpacity(0.7)]) : null,
                color: isOn ? null : iconBg,
                borderRadius: BorderRadius.circular(18),
                boxShadow: isOn ? [BoxShadow(color: accentColor.withOpacity(0.4), blurRadius: 12, offset: const Offset(0, 4))] : null,
              ),
              child: Icon(icon,
                color: isOn ? Colors.white : (isDarkMode ? AppTheme.textSecondary : _lightTextSecondary),
                size: 30),
            ),
            const SizedBox(width: 18),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: titleColor, letterSpacing: 0.3)),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(subtitle, style: TextStyle(fontSize: 12, color: subtitleColor)),
              ],
              const SizedBox(height: 6),
              Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  width: 8, height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isOn ? const Color(0xFF4ADE80) : (isDarkMode ? AppTheme.textSecondary : _lightTextSecondary).withOpacity(0.4),
                    boxShadow: isOn ? [BoxShadow(color: const Color(0xFF4ADE80).withOpacity(0.6), blurRadius: 6)] : null,
                  ),
                ),
                const SizedBox(width: 6),
                Text(isOn ? 'Đang bật' : 'Đang tắt',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                    color: isOn ? const Color(0xFF4ADE80) : (isDarkMode ? AppTheme.textSecondary : _lightTextSecondary).withOpacity(0.6))),
              ]),
            ])),
            if (onTimerTap != null)
              GestureDetector(
                onTap: onTimerTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 36, height: 36,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: isDarkMode ? AppTheme.surfaceLight : _lightSurfaceIcon,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.timer_rounded, size: 18,
                    color: isDarkMode ? AppTheme.textSecondary : _lightTextSecondary),
                ),
              ),
            Transform.scale(scale: 0.9, child: Switch(
              value: isOn, onChanged: onToggle,
              activeColor: Colors.white, activeTrackColor: accentColor,
              inactiveThumbColor: isDarkMode ? AppTheme.textSecondary : _lightTextSecondary,
              inactiveTrackColor: isDarkMode ? AppTheme.surfaceLight : _lightSurfaceIcon,
            )),
          ]),
        ),
      ),
    );
  }
}

class GateControlCard extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final bool isDarkMode;

  const GateControlCard({
    super.key,
    required this.isOpen,
    required this.onOpen,
    required this.onClose,
    this.isDarkMode = true,
  });

  @override
  Widget build(BuildContext context) {
    final cardBg = isDarkMode ? AppTheme.surface : _lightSurface;
    final borderColor = isDarkMode ? AppTheme.cardBorder : _lightBorder;
    final textPrimary = isDarkMode ? AppTheme.textPrimary : _lightTextPrimary;
    final textSecondary = isDarkMode ? AppTheme.textSecondary : _lightTextSecondary;
    final inactiveBg = isDarkMode ? AppTheme.surfaceLight : _lightSurfaceIcon;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDarkMode ? 0.3 : 0.08), blurRadius: 8, offset: const Offset(0, 4))],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 350), width: 58, height: 58,
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                  colors: isOpen ? [AppTheme.accent, const Color(0xFF2BAE8E)] : [inactiveBg, cardBg]),
                borderRadius: BorderRadius.circular(18),
                boxShadow: isOpen ? [BoxShadow(color: AppTheme.accent.withOpacity(0.4), blurRadius: 12, offset: const Offset(0, 4))] : null),
              child: Icon(isOpen ? Icons.sensor_door : Icons.door_front_door,
                color: isOpen ? Colors.white : textSecondary, size: 30),
            ),
            const SizedBox(width: 18),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Cổng thông minh', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary)),
              const SizedBox(height: 6),
              Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 350), width: 8, height: 8,
                  decoration: BoxDecoration(shape: BoxShape.circle,
                    color: isOpen ? AppTheme.accent : textSecondary.withOpacity(0.4),
                    boxShadow: isOpen ? [BoxShadow(color: AppTheme.accent.withOpacity(0.6), blurRadius: 6)] : null)),
                const SizedBox(width: 6),
                Text(isOpen ? 'Đang mở' : 'Đang đóng',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                    color: isOpen ? AppTheme.accent : textSecondary.withOpacity(0.6))),
              ]),
            ])),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: GestureDetector(onTap: onOpen, child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), height: 46,
              decoration: BoxDecoration(
                gradient: isOpen ? AppTheme.accentGradient : null,
                color: isOpen ? null : inactiveBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: isOpen ? Colors.transparent : borderColor)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_open_rounded, color: isOpen ? Colors.white : textSecondary, size: 18),
                const SizedBox(width: 6),
                Text('Mở cổng', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14,
                    color: isOpen ? Colors.white : textSecondary)),
              ])))),
            const SizedBox(width: 12),
            Expanded(child: GestureDetector(onTap: onClose, child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), height: 46,
              decoration: BoxDecoration(
                gradient: !isOpen ? AppTheme.accentGradient : null,
                color: !isOpen ? null : inactiveBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: !isOpen ? Colors.transparent : borderColor)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_rounded, color: !isOpen ? Colors.white : textSecondary, size: 18),
                const SizedBox(width: 6),
                Text('Đóng cổng', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14,
                    color: !isOpen ? Colors.white : textSecondary)),
              ])))),
          ]),
        ]),
      ),
    );
  }
}
