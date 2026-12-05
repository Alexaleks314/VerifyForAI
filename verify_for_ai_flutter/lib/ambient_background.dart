import 'package:flutter/material.dart';

class AmbientBackground extends StatelessWidget {
  final Widget child;

  const AmbientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0xFF0A1222),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF111D34), Color(0xFF0A1222), Color(0xFF10182B)],
          ),
        ),
      ),
      Positioned(
        top: -310,
        left: -250,
        child: _glow(const Color(0xFF2862F5), 720),
      ),
      Positioned(
        right: -320,
        bottom: -360,
        child: _glow(const Color(0xFF21A6A6), 760),
      ),
      Positioned(
        top: 520,
        left: 520,
        child: _glow(const Color(0xFF623DF5), 520),
      ),
      Positioned.fill(child: child),
    ],
  );

  Widget _glow(Color color, double size) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
        ),
      ),
    ),
  );
}
