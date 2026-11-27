import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'security_models.dart';

class UnlockAnimation extends StatefulWidget {
  const UnlockAnimation({
    super.key,
    required this.method,
    required this.style,
    required this.location,
    required this.state,
    this.onFinished,
  });

  final UnlockMethod method;
  final Object style;
  final FingerprintLocation location;
  final UnlockVisualState state;
  final VoidCallback? onFinished;

  @override
  State<UnlockAnimation> createState() => _UnlockAnimationState();
}

enum UnlockVisualState { scanning, success, denied }

class _UnlockAnimationState extends State<UnlockAnimation>
    with TickerProviderStateMixin {
  late final AnimationController _pulse;
  late final AnimationController _spin;
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    if (widget.state == UnlockVisualState.denied) _shake.forward();
  }

  @override
  void didUpdateWidget(covariant UnlockAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state == UnlockVisualState.denied &&
        oldWidget.state != UnlockVisualState.denied) {
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _spin.dispose();
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.state == UnlockVisualState.success
        ? 'Unlocked'
        : widget.state == UnlockVisualState.denied
            ? 'Try again'
            : 'Authenticating';

    return AnimatedBuilder(
      animation: Listenable.merge([_pulse, _spin, _shake]),
      builder: (_, __) {
        final shake = widget.state == UnlockVisualState.denied
            ? math.sin(_shake.value * math.pi * 8) * 8
            : 0.0;

        return Transform.translate(
          offset: Offset(shake, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 190,
                height: 190,
                child: CustomPaint(
                  painter: _UnlockPainter(
                    method: widget.method,
                    style: widget.style,
                    location: widget.location,
                    state: widget.state,
                    pulse: _pulse.value,
                    spin: _spin.value,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  title,
                  key: ValueKey(title),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _UnlockPainter extends CustomPainter {
  _UnlockPainter({
    required this.method,
    required this.style,
    required this.location,
    required this.state,
    required this.pulse,
    required this.spin,
  });

  final UnlockMethod method;
  final Object style;
  final FingerprintLocation location;
  final UnlockVisualState state;
  final double pulse;
  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final center = Offset(size.width / 2, size.height / 2);
    final success = state == UnlockVisualState.success;
    final denied = state == UnlockVisualState.denied;

    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = denied
          ? Colors.redAccent
          : success
              ? Colors.greenAccent
              : Colors.white;

    final soft = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = base.color.withAlpha(100);

    canvas.save();
    canvas.translate(-c.dx + center.dx, -c.dy + center.dy);

    if (method == UnlockMethod.face) {
      _face(canvas, size, base, soft);
    } else if (method == UnlockMethod.fingerprint) {
      _fingerprint(canvas, size, base, soft);
    } else {
      _password(canvas, size, base, soft);
    }

    canvas.restore();
  }

  void _face(Canvas canvas, Size s, Paint p, Paint soft) {
    final r = Rect.fromCenter(
      center: s.center(Offset.zero),
      width: 110,
      height: 140,
    );

    if (style == FaceAnimationStyle.faceIdScan) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(52)),
        soft,
      );
      final y = r.top + r.height * pulse;
      canvas.drawLine(Offset(r.left, y), Offset(r.right, y), p);
      for (final dx in [-18.0, 0.0, 18.0]) {
        canvas.drawCircle(
          Offset(s.width / 2 + dx, s.height / 2 - 8),
          4,
          p,
        );
      }
    } else if (style == FaceAnimationStyle.depthGrid) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(52)),
        p,
      );
      for (int i = -2; i <= 2; i++) {
        final x = s.width / 2 + i * 22.0;
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), soft);
      }
      for (int i = -3; i <= 3; i++) {
        final y = s.height / 2 + i * 20.0;
        canvas.drawLine(Offset(r.left, y), Offset(r.right, y), soft);
      }
    } else if (style == FaceAnimationStyle.orbitalMesh) {
      for (int i = 0; i < 4; i++) {
        canvas.save();
        canvas.translate(s.width / 2, s.height / 2);
        canvas.rotate(spin * math.pi * 2 + i * .8);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 145.0 - i * 18, height: 105.0 + i * 10),
          p,
        );
        canvas.restore();
      }
    } else if (style == FaceAnimationStyle.dotMatrix) {
      for (int y = -4; y <= 4; y++) {
        for (int x = -3; x <= 3; x++) {
          final wave = math.sin((x + y) * .6 + pulse * math.pi * 2);
          final rr = 2.5 + wave.abs() * 1.5;
          canvas.drawCircle(
            Offset(s.width / 2 + x * 18.0, s.height / 2 + y * 18.0),
            rr,
            p,
          );
        }
      }
    } else if (style == FaceAnimationStyle.liquidFrame) {
      final path = Path();
      for (int i = 0; i <= 80; i++) {
        final t = i / 80;
        final a = t * math.pi * 2;
        final x = s.width / 2 + 70 * math.cos(a);
        final y = s.height / 2 + 82 * math.sin(a) +
            math.sin(a * 3 + pulse * math.pi * 2) * 8;
        if (i == 0) path.moveTo(x, y); else path.lineTo(x, y);
      }
      canvas.drawPath(path, p);
    } else {
      canvas.drawCircle(s.center(Offset.zero), 70, p);
      canvas.drawCircle(
        s.center(Offset.zero),
        45 + pulse * 22,
        soft,
      );
      canvas.drawArc(
        r,
        spin * math.pi * 2,
        math.pi * 1.4,
        false,
        p,
      );
    }
  }

  void _fingerprint(Canvas canvas, Size s, Paint p, Paint soft) {
    final center = s.center(Offset.zero);
    final shift = switch (location) {
      FingerprintLocation.back => const Offset(0, 8),
      FingerprintLocation.side => const Offset(65, 0),
      FingerprintLocation.screen => const Offset(0, 0),
    };
    final c = center + shift;

    if (style == FingerprintAnimationStyle.haloPulse) {
      canvas.drawCircle(c, 40 + pulse * 35, soft);
      canvas.drawCircle(c, 62 + pulse * 20, soft);
      _printLines(canvas, c, p);
    } else if (style == FingerprintAnimationStyle.glassRipple) {
      _printLines(canvas, c, p);
      for (int i = 0; i < 4; i++) {
        canvas.drawCircle(c, 30 + i * 17 + pulse * 16, soft);
      }
    } else if (style == FingerprintAnimationStyle.eclipseOrbit) {
      canvas.drawCircle(c, 42, p);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(spin * math.pi * 2);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 150, height: 45),
        soft,
      );
      canvas.restore();
      _printLines(canvas, c, p);
    } else if (style == FingerprintAnimationStyle.scanLine) {
      _printLines(canvas, c, p);
      final y = c.dy - 70 + pulse * 140;
      canvas.drawLine(Offset(c.dx - 62, y), Offset(c.dx + 62, y), p);
    } else if (style == FingerprintAnimationStyle.constellation) {
      _printLines(canvas, c, soft);
      for (int i = 0; i < 18; i++) {
        final a = i * math.pi * 2 / 18 + spin * math.pi * 2;
        final rr = 30 + (i % 3) * 15.0;
        canvas.drawCircle(
          Offset(c.dx + math.cos(a) * rr, c.dy + math.sin(a) * rr),
          2.4,
          p,
        );
      }
    } else {
      _printLines(canvas, c, p);
      final path = Path();
      for (int i = 0; i <= 70; i++) {
        final t = i / 70;
        final a = t * math.pi * 2;
        final x = c.dx + 74 * math.cos(a);
        final y = c.dy + 74 * math.sin(a) * .75 +
            math.sin(a * 4 + pulse * math.pi * 2) * 6;
        if (i == 0) path.moveTo(x, y); else path.lineTo(x, y);
      }
      canvas.drawPath(path, soft);
    }
  }

  void _printLines(Canvas canvas, Offset c, Paint p) {
    for (int i = 0; i < 6; i++) {
      final r = 12.0 + i * 9;
      canvas.drawOval(
        Rect.fromCenter(center: c, width: r * 1.25, height: r * 1.7),
        p,
      );
    }
  }

  void _password(Canvas canvas, Size s, Paint p, Paint soft) {
    final center = s.center(Offset.zero);
    if (style == PasswordAnimationStyle.eclipseDots) {
      for (int i = 0; i < 6; i++) {
        canvas.drawCircle(
          Offset(center.dx + (i - 2.5) * 24, center.dy),
          7,
          i < (pulse * 6).floor() ? p : soft,
        );
      }
      canvas.drawCircle(center, 74, soft);
    } else if (style == PasswordAnimationStyle.orbitDigits) {
      canvas.drawCircle(center, 55, soft);
      for (int i = 0; i < 8; i++) {
        final a = i * math.pi * 2 / 8 + spin * math.pi * 2;
        canvas.drawCircle(
          Offset(center.dx + math.cos(a) * 62, center.dy + math.sin(a) * 62),
          5,
          p,
        );
      }
    } else if (style == PasswordAnimationStyle.depthUnlock) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: 130, height: 160),
          const Radius.circular(28),
        ),
        soft,
      );
      canvas.drawCircle(center, 28 + pulse * 20, p);
    } else {
      for (int i = 0; i < 9; i++) {
        final x = center.dx + (i % 3 - 1) * 42;
        final y = center.dy + (i ~/ 3 - 1) * 42;
        final double rr = 10.0 + (style == PasswordAnimationStyle.liquidKeys
            ? math.sin(pulse * math.pi * 2 + i) * 3
            : 0);
        canvas.drawCircle(Offset(x, y), rr, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _UnlockPainter old) => true;
}
