import 'package:flutter/material.dart';

/// Global rect of the widget behind [context] (used to animate app launches from the icon).
Rect globalRectOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is RenderBox && box.hasSize) {
    final o = box.localToGlobal(Offset.zero);
    return o & box.size;
  }
  return Rect.zero;
}
