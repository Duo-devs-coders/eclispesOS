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
    final inten = Curves.easeOut.transform(t.clamp(0.0, 1.0).toDouble());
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
    if (inten <= .01) return;
    final lite = Prefs.i.lite;
    final ph = (DateTime.now().millisecondsSinceEpoch % 100000) / 1000.0;
    final a = inten.clamp(0.0, 1.0).toDouble();
    const maxH = 62.0;
    final R = base + maxH + 6;
    // heat haze / glow
    canvas.drawCircle(
      c,
      base + 64,
      Paint()
        ..shader = RadialGradient(colors: <Color>[Colors.transparent, const Color(0xFFFF8A1E).withAlpha((a * 120).round()), const Color(0xFFFF3B00).withAlpha((a * 50).round()), Colors.transparent], stops: <double>[(base - 6) / (base + 64), (base + 6) / (base + 64), (base + 26) / (base + 64), 1.0])
            .createShader(Rect.fromCircle(center: c, radius: base + 64)),
    );
    const n = 34;
    final layers = <(double, double, double)>[(1.0, 9.5, lite ? 0 : 5), (.74, 6.2, lite ? 0 : 2), (.44, 3.6, 0)];
    for (final L in layers) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        final ang = i / n * math.pi * 2;
        // each tongue licks with its own slow + fast flicker, like real fire
        final slow = .5 + .5 * math.sin(ph * 3.1 + i * 2.17);
        final fast = .5 + .5 * math.sin(ph * 11.3 + i * 5.31 + math.sin(ph * 2 + i));
        final h = (14 + 40 * _n(i)) * a * (.45 + .55 * slow) * (.75 + .5 * fast) * L.$1;
        final w = L.$2 / base;
        final lean = math.sin(ph * 4.2 + i * 1.3) * .22 + .12; // sways and curls
        final bl = _p(c, base - 2, ang - w);
        final br = _p(c, base - 2, ang + w);
        final tip = _p(c, base + h, ang + lean);
        final cl = _p(c, base + h * .5, ang - w * 1.7 + lean * .5);
        final cr = _p(c, base + h * .5, ang + w * 1.7 + lean * .5);
        if (i == 0) path.moveTo(bl.dx, bl.dy);
        path.lineTo(bl.dx, bl.dy);
        path.quadraticBezierTo(cl.dx, cl.dy, tip.dx, tip.dy);
        path.quadraticBezierTo(cr.dx, cr.dy, br.dx, br.dy);
      }
      path.close();
      final paint = Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: <Color>[
            const Color(0xFFFFF7D0).withAlpha((a * 255).round()),
            const Color(0xFFFFC23A).withAlpha((a * 240).round()),
            const Color(0xFFFF6A10).withAlpha((a * 215).round()),
            const Color(0xFFC81E00).withAlpha(0),
          ],
          stops: <double>[(base - 2) / R, (base + 10) / R, (base + 28) / R, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: R));
      if (L.$3 > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, L.$3.toDouble());
      canvas.drawPath(path, paint);
    }
    // sparks drifting up and away
    final ember = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < (lite ? 8 : 20); i++) {
      final life = ((ph * .9 + _n(i * 3)) % 1.0);
      final ang = _n(i * 7) * math.pi * 2;
      final r = base + 6 + life * (40 + 46 * _n(i * 5));
      final pos = _p(c, r, ang + math.sin(ph * 3 + i) * .18) + Offset(0, -life * 14);
      ember.color = Color.lerp(const Color(0xFFFFE08A), const Color(0xFFFF4A10), life)!.withAlpha(((1 - life) * 230 * a).round());
      canvas.drawCircle(pos, 1.2 + 1.5 * (1 - life), ember);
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
