import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'island_controller.dart';

/// Metaball bridge between two circles (Hiroyuki Sato's construction).
/// Returns null when the circles are merged or too far apart to connect.
Path? metaballPath(Offset c1, double r1, Offset c2, double r2, {double v = .5, double handle = 2.4, double reach = 2.6}) {
  final dx = c2.dx - c1.dx;
  final dy = c2.dy - c1.dy;
  final d = math.sqrt(dx * dx + dy * dy);
  if (r1 <= 0 || r2 <= 0) return null;
  if (d > r1 + r2 * reach || d <= (r1 - r2).abs()) return null;
  var u1 = 0.0;
  var u2 = 0.0;
  if (d < r1 + r2) {
    u1 = math.acos(((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d)).clamp(-1.0, 1.0).toDouble());
    u2 = math.acos(((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d)).clamp(-1.0, 1.0).toDouble());
  }
  final angleBetween = math.atan2(dy, dx);
  final maxSpread = math.acos(((r1 - r2) / d).clamp(-1.0, 1.0).toDouble());
  final a1 = angleBetween + u1 + (maxSpread - u1) * v;
  final a2 = angleBetween - u1 - (maxSpread - u1) * v;
  final a3 = angleBetween + math.pi - u2 - (math.pi - u2 - maxSpread) * v;
  final a4 = angleBetween - math.pi + u2 + (math.pi - u2 - maxSpread) * v;

  Offset pt(Offset c, double r, double a) => Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
  final p1a = pt(c1, r1, a1);
  final p1b = pt(c1, r1, a2);
  final p2a = pt(c2, r2, a3);
  final p2b = pt(c2, r2, a4);

  final total = r1 + r2;
  var d2 = math.min(v * handle, (p1a - p2a).distance / total);
  d2 *= math.min(1.0, d * 2 / total);
  final h1 = r1 * d2;
  final h2 = r2 * d2;
  Offset hp(Offset p, double a, double h) => Offset(p.dx + h * math.cos(a), p.dy + h * math.sin(a));

  return Path()
    ..moveTo(p1a.dx, p1a.dy)
    ..cubicTo(hp(p1a, a1 - math.pi / 2, h1).dx, hp(p1a, a1 - math.pi / 2, h1).dy, hp(p2a, a3 + math.pi / 2, h2).dx,
        hp(p2a, a3 + math.pi / 2, h2).dy, p2a.dx, p2a.dy)
    ..lineTo(p2b.dx, p2b.dy)
    ..cubicTo(hp(p2b, a4 - math.pi / 2, h2).dx, hp(p2b, a4 - math.pi / 2, h2).dy, hp(p1b, a2 + math.pi / 2, h1).dx,
        hp(p1b, a2 + math.pi / 2, h1).dy, p1b.dx, p1b.dy)
    ..close();
}

String timeLabel(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 45) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

/// App icon / artwork / glyph in a rounded square (or circle).
class ActivityBadge extends StatelessWidget {
  const ActivityBadge({super.key, required this.activity, required this.size, this.circle = false});
  final IslandActivity activity;
  final double size;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final Uint8List? bytes = activity.art ?? activity.icon;
    final radius = circle ? size / 2 : size * .27;
    Widget inner;
    if (bytes != null) {
      inner = Image.memory(bytes, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: (size * 3).round());
    } else {
      inner = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[activity.accent, Color.lerp(activity.accent, Colors.black, .35)!],
          ),
        ),
        child: Icon(activity.glyph, size: size * .58, color: Colors.white),
      );
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: SizedBox(width: size, height: size, child: inner));
  }
}

class RingProgress extends StatelessWidget {
  const RingProgress({super.key, required this.value, required this.size, required this.color, this.child});
  final double value;
  final double size;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _RingPainter(value, color), child: Center(child: child)),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 1.6;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = Colors.white.withAlpha(36);
    canvas.drawCircle(c, r, track);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, math.pi * 2 * value.clamp(0.0, 1.0).toDouble(), false, arc);
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) => o.value != value || o.color != color;
}

/// Tiny audio visualizer; only animates while [playing].
class EqualizerBars extends StatefulWidget {
  const EqualizerBars({super.key, required this.playing, this.color = Colors.white, this.height = 14});
  final bool playing;
  final Color color;
  final double height;

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant EqualizerBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) _c.repeat();
    if (!widget.playing && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final bars = <Widget>[];
        for (var i = 0; i < 4; i++) {
          final t = widget.playing ? (math.sin((_c.value * 2 * math.pi) + i * 1.3) * .5 + .5) : .25;
          bars.add(Container(
            width: 2.6,
            height: widget.height * (.28 + .72 * t),
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)),
          ));
        }
        return SizedBox(
          height: widget.height,
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: bars),
        );
      },
    );
  }
}

/// Small white pill button used in expanded islands.
class IslandButton extends StatelessWidget {
  const IslandButton({super.key, required this.label, required this.onTap, this.color});
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color ?? Colors.white.withAlpha(30),
            borderRadius: BorderRadius.circular(19),
          ),
          child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
        ),
      );
}
