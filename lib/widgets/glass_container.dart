import 'dart:ui';
import 'package:flutter/material.dart';

// =====================================
// LIQUID GLASS CONTAINER
// =====================================

class GlassContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsets? padding;
  final EdgeInsets? margin;
  final Color tint;
  final double blur;
  final double opacity;

  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.padding,
    this.margin,
    this.tint = Colors.white,
    this.blur = 24,
    this.opacity = 0.10,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tint.withOpacity(opacity + 0.06), tint.withOpacity(opacity - 0.04)],
              ),
              borderRadius: borderRadius,
              border: Border(
                top:    BorderSide(color: tint.withOpacity(0.45), width: 1.5),
                left:   BorderSide(color: tint.withOpacity(0.25), width: 1.0),
                right:  BorderSide(color: tint.withOpacity(0.10), width: 1.0),
                bottom: BorderSide(color: tint.withOpacity(0.10), width: 1.0),
              ),
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
