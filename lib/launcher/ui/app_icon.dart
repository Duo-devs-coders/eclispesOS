import 'package:flutter/material.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';

ShapeBorder iconShapeBorder(IconShape s, double size) {
  switch (s) {
    case IconShape.squircle:
      return ContinuousRectangleBorder(borderRadius: BorderRadius.circular(size * .42));
    case IconShape.rounded:
      return RoundedRectangleBorder(borderRadius: BorderRadius.circular(size * .24));
    case IconShape.circle:
      return const CircleBorder();
    case IconShape.square:
      return RoundedRectangleBorder(borderRadius: BorderRadius.circular(size * .08));
  }
}

/// An app icon clipped to the user's chosen icon shape.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.app, required this.size, this.shadow = true});
  final LauncherApp? app;
  final double size;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) {
        final shape = iconShapeBorder(Prefs.i.iconShape, size);
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final bytes = app?.icon;
        final child = bytes != null
            ? Image.memory(bytes, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: (size * dpr).round(), filterQuality: Prefs.i.lite ? FilterQuality.low : FilterQuality.medium)
            : Container(
                width: size,
                height: size,
                color: Colors.white24,
                child: Icon(Icons.apps_rounded, size: size * .5, color: Colors.white70),
              );
        return DecoratedBox(
          decoration: ShapeDecoration(
            shape: shape,
            shadows: shadow && !Prefs.i.lite ? const <BoxShadow>[BoxShadow(color: Color(0x40000000), blurRadius: 10, spreadRadius: -3, offset: Offset(0, 5))] : null,
          ),
          child: ClipPath(clipper: ShapeBorderClipper(shape: shape), clipBehavior: Prefs.i.lite ? Clip.hardEdge : Clip.antiAlias, child: child),
        );
      },
    );
  }
}
