import 'package:flutter/material.dart';

Widget softFadeScaleTransition(Widget child, Animation<double> animation) {
  final curve = CurvedAnimation(
    parent: animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  return FadeTransition(
    opacity: curve,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.97, end: 1).animate(curve),
      child: child,
    ),
  );
}
