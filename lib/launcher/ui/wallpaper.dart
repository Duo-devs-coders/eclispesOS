import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';
import '../../theme/exclipse_theme.dart';

/// Home wallpaper with page parallax. Built-in animated gradients, a picked image,
/// or the system wallpaper.
class WallpaperLayer extends StatefulWidget {
  const WallpaperLayer({super.key, this.pageOffset, this.pages = 1, this.blur = 0});

  /// Current (fractional) page position, for parallax.
  final ValueNotifier<double>? pageOffset;
  final int pages;
  final double blur;

  @override
  State<WallpaperLayer> createState() => _WallpaperLayerState();
}


class _WallpaperLayerState extends State<WallpaperLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 70));
  Uint8List? _systemBytes;
  bool _loadingSystem = false;

  @override
  void initState() {
    super.initState();
    Prefs.i.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    Prefs.i.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  void _sync() {
    final p = Prefs.i;
    final animate = !p.perfMode && p.animatedWallpaper && p.wallpaper != WallpaperKind.image && p.wallpaper != WallpaperKind.system && p.motionScale > 0;
    if (animate && !_c.isAnimating) _c.repeat();
    if (!animate && _c.isAnimating) _c.stop();
    if (p.wallpaper == WallpaperKind.system && _systemBytes == null && !_loadingSystem) {
      _loadingSystem = true;
      Native.systemWallpaper().then((b) {
        _loadingSystem = false;
        if (mounted) setState(() => _systemBytes = b);
      });
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Prefs.i;
    Widget base;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final width = MediaQuery.sizeOf(context).width;
    if (p.wallpaper == WallpaperKind.image && p.wallpaperPath != null && File(p.wallpaperPath!).existsSync()) {
      base = Image.file(File(p.wallpaperPath!), fit: BoxFit.cover, cacheWidth: (width * dpr).round(), gaplessPlayback: true);
    } else if (p.wallpaper == WallpaperKind.system && _systemBytes != null) {
      base = Image.memory(_systemBytes!, fit: BoxFit.cover, gaplessPlayback: true);
    } else {
      final kind = (p.wallpaper == WallpaperKind.image || p.wallpaper == WallpaperKind.system) ? WallpaperKind.eclipse : p.wallpaper;
      final colors = ExclipseTheme.wallpaperColors(kind);
      base = AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _BlobPainter(colors, _c.value), size: Size.infinite),
      );
    }

    Widget layer = SizedBox.expand(child: base);
    if (p.parallax && widget.pageOffset != null && widget.pages > 1) {
      layer = AnimatedBuilder(
        animation: widget.pageOffset!,
        builder: (_, child) {
          final off = widget.pageOffset!.value - (widget.pages - 1) / 2;
          return Transform.translate(offset: Offset(-off * 26, 0), child: Transform.scale(scale: 1.14, child: child));
        },
        child: layer,
      );
    }
    return RepaintBoundary(
      child: Stack(fit: StackFit.expand, children: <Widget>[
        layer,
        if (p.wallpaperDim > 0) ColoredBox(color: Colors.black.withAlpha((p.wallpaperDim * 255).round())),
      ]),
    );
  }
}

class _BlobPainter extends CustomPainter {
  _BlobPainter(this.colors, this.t);
  final List<Color> colors;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[colors[0], colors[1], colors[2]],
          stops: const <double>[0, .55, 1],
        ).createShader(rect),
    );
    final a = t * 2 * math.pi;
    void blob(Offset c, double r, Color col, double alpha) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: <Color>[col.withAlpha((alpha * 255).round()), col.withAlpha(0)]).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    blob(Offset(size.width * (.25 + .12 * math.sin(a)), size.height * (.22 + .06 * math.cos(a * 2))), size.width * .85, colors[3], .42);
    blob(Offset(size.width * (.8 + .1 * math.cos(a * 1)), size.height * (.62 + .08 * math.sin(a))), size.width * .9, colors[2], .55);
    blob(Offset(size.width * (.4 + .15 * math.sin(a * 3)), size.height * (.95 + .03 * math.cos(a))), size.width * .8, colors[1], .6);
  }

  @override
  bool shouldRepaint(covariant _BlobPainter o) => o.t != t || o.colors != colors;
}
