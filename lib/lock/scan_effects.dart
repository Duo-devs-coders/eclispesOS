import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/prefs.dart';

String scanEffectLabel(ScanEffect e) => switch (e) {
      ScanEffect.flames => 'Flames',
      ScanEffect.liquid => 'Liquid ripple',
      ScanEffect.sparkle => 'Sparkle',
      ScanEffect.electric => 'Electric',
      ScanEffect.orbit => 'Nebula',
    };

Color scanEffectColor(ScanEffect e) => switch (e) {
      ScanEffect.flames => const Color(0xFFFFB86B),
      ScanEffect.liquid => const Color(0xFF5EE7FF),
      ScanEffect.sparkle => const Color(0xFFFFE9A8),
      ScanEffect.electric => const Color(0xFF9CD4FF),
      ScanEffect.orbit => const Color(0xFFC59BFF),
    };

final List<double> _r = (() {
  final g = math.Random(11);
  return List<double>.generate(512, (_) => g.nextDouble());
})();
double _n(int i) => _r[i % _r.length];

/// Effects drawn around the fingerprint while it scans. [t] runs 0..1.
class ScanEffectPainter extends CustomPainter {
  ScanEffectPainter(this.effect, this.t);
  final ScanEffect effect;
  final double t;

  static const double base = 46;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final inten = t < .72 ? Curves.easeOut.transform(t / .72) : Curves.easeIn.transform(((1 - t) / .28).clamp(0.0, 1.0).toDouble());
    switch (effect) {
      case ScanEffect.flames:
        _flames(canvas, c, inten);
      case ScanEffect.liquid:
        _liquid(canvas, c);
      case ScanEffect.sparkle:
        _sparkle(canvas, c, inten);
      case ScanEffect.electric:
        _electric(canvas, c, inten);
      case ScanEffect.orbit:
        _orbit(canvas, c);
    }
  }

  Offset _p(Offset c, double r, double a) => c + Offset(math.cos(a), math.sin(a)) * r;

  void _flames(Canvas canvas, Offset c, double inten) {
    canvas.drawCircle(c, base + 4, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..color = const Color(0xFFFF7A1A).withAlpha((inten * 150).round())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    const n = 40;
    final outer = Paint()..color = const Color(0xFFFF5A12).withAlpha((inten * 230).round())..blendMode = BlendMode.plus;
    final mid = Paint()..color = const Color(0xFFFFA21A).withAlpha((inten * 235).round())..blendMode = BlendMode.plus;
    final core = Paint()..color = const Color(0xFFFFE27A).withAlpha((inten * 240).round())..blendMode = BlendMode.plus;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      final flick = .55 + .45 * math.sin(t * 30 + i * 1.9) * math.sin(t * 17 + i * .7);
      final h = (16 + 30 * _n(i)) * inten * (.65 + .6 * flick);
      final sway = math.sin(t * 22 + i) * .12;
      for (final layer in <(Paint, double, double)>[(outer, 1.0, 7.5), (mid, .72, 5.2), (core, .42, 3.0)]) {
        final hh = h * layer.$2;
        final w = layer.$3 / base;
        final bl = _p(c, base, a - w);
        final br = _p(c, base, a + w);
        final tip = _p(c, base + hh, a + sway);
        final path = Path()
          ..moveTo(bl.dx, bl.dy)
          ..quadraticBezierTo(_p(c, base + hh * .55, a - w * 1.5).dx, _p(c, base + hh * .55, a - w * 1.5).dy, tip.dx, tip.dy)
          ..quadraticBezierTo(_p(c, base + hh * .55, a + w * 1.5).dx, _p(c, base + hh * .55, a + w * 1.5).dy, br.dx, br.dy)
          ..close();
        canvas.drawPath(path, layer.$1);
      }
    }
    // rising embers
    final ember = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 22; i++) {
      final life = ((t * 1.3 + _n(i * 3)) % 1.0);
      final a = _n(i * 7) * math.pi * 2;
      final r = base + 8 + life * (46 + 40 * _n(i * 5));
      ember.color = Color.lerp(const Color(0xFFFFD36A), const Color(0xFFFF4A10), life)!.withAlpha(((1 - life) * 220 * inten).round());
      canvas.drawCircle(_p(c, r, a + life * .8), 1.4 + 1.6 * (1 - life), ember);
    }
  }

  void _liquid(Canvas canvas, Offset c) {
    const col = Color(0xFF5EE7FF);
    for (var k = 0; k < 3; k++) {
      final tt = (t * 1.25 - k * .14).clamp(0.0, 1.0).toDouble();
      if (tt <= 0) continue;
      final e = Curves.easeOutCubic.transform(tt);
      final r0 = base + 6 + 96 * e;
      final wob = 7 * (1 - tt);
      final path = Path();
      const steps = 72;
      for (var i = 0; i <= steps; i++) {
        final a = i / steps * math.pi * 2;
        final r = r0 + math.sin(a * 5 + t * 14 + k * 1.3) * wob + math.sin(a * 3 - t * 9) * wob * .6;
        final p = _p(c, r, a);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = col.withAlpha(((1 - tt) * 26).round()));
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 4.5 - k * 1.1..color = Colors.white.withAlpha(((1 - tt) * 200).round()));
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 16..color = col.withAlpha(((1 - tt) * 70).round())..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    // flung droplets
    final d = Paint();
    for (var i = 0; i < 14; i++) {
      final tt = (t * 1.2 - .08 - _n(i) * .12).clamp(0.0, 1.0).toDouble();
      if (tt <= 0 || tt >= 1) continue;
      final a = _n(i * 4) * math.pi * 2;
      final r = base + 10 + Curves.easeOutQuad.transform(tt) * (60 + 70 * _n(i * 9));
      d.color = Colors.white.withAlpha(((1 - tt) * 230).round());
      canvas.drawCircle(_p(c, r, a), 2.2 + 3 * (1 - tt), d);
    }
  }

  void _sparkle(Canvas canvas, Offset c, double inten) {
    canvas.drawCircle(c, base + 2, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white.withAlpha((inten * 140).round()));
    final glow = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 34; i++) {
      final birth = _n(i) * .55;
      final life = ((t * 1.45 - birth)).clamp(0.0, 1.0).toDouble();
      if (life <= 0 || life >= 1) continue;
      final a = _n(i * 5) * math.pi * 2;
      final r = base + 4 + _n(i * 11) * 92 * Curves.easeOut.transform(life);
      final tw = math.sin(life * math.pi);
      final size = (4 + 9 * _n(i * 13)) * tw;
      final p = _p(c, r, a);
      final warm = _n(i * 17) > .5;
      glow.color = (warm ? const Color(0xFFFFE9A8) : Colors.white).withAlpha((tw * 255).round());
      canvas.drawPath(_star(p, size, 1 + life * .6), glow);
      canvas.drawCircle(p, size * .7, Paint()..color = glow.color.withAlpha((tw * 60).round())..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    }
  }

  Path _star(Offset p, double r, double rot) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + rot;
      final rr = i.isEven ? r : r * .22;
      final q = p + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    return path..close();
  }

  void _electric(Canvas canvas, Offset c, double inten) {
    final frame = (t * 22).floor();
    final g = math.Random(frame * 31 + 5);
    canvas.drawCircle(c, base + 2, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFF9CD4FF).withAlpha(((.55 + .45 * g.nextDouble()) * inten * 255).round()));
    for (var i = 0; i < 9; i++) {
      final a = (i / 9) * math.pi * 2 + g.nextDouble() * .5;
      final len = (34 + 50 * g.nextDouble()) * inten;
      var p = _p(c, base, a);
      final path = Path()..moveTo(p.dx, p.dy);
      const segs = 7;
      for (var k = 1; k <= segs; k++) {
        final r = base + len * k / segs;
        p = _p(c, r, a + (g.nextDouble() - .5) * .26);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..strokeJoin = StrokeJoin.round..color = const Color(0xFF4FA8FF).withAlpha((inten * 90).round())..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeJoin = StrokeJoin.round..color = Colors.white.withAlpha((inten * 255).round()));
    }
  }

  void _orbit(Canvas canvas, Offset c) {
    final e = Curves.easeInOutCubic.transform(t);
    final glow = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 46; i++) {
      final a0 = _n(i) * math.pi * 2;
      final spin = t * (5 + 4 * _n(i * 3)) * (i.isEven ? 1 : -1);
      final rr = (base + 10 + 80 * _n(i * 7)) * (1 - .75 * e) + 6;
      final p = _p(c, rr, a0 + spin);
      final col = Color.lerp(const Color(0xFF8A5BFF), const Color(0xFFFF7AD1), _n(i * 5))!;
      glow.color = col.withAlpha((math.sin(t * math.pi) * 230).round());
      canvas.drawCircle(p, 1.6 + 2.4 * _n(i * 9), glow);
    }
    if (t > .72) {
      final f = ((t - .72) / .28).clamp(0.0, 1.0).toDouble();
      canvas.drawCircle(c, base * (.8 + f * 1.5), Paint()..color = Colors.white.withAlpha(((1 - f) * 90).round())..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    }
  }

  @override
  bool shouldRepaint(covariant ScanEffectPainter old) => old.t != t || old.effect != effect;
}
