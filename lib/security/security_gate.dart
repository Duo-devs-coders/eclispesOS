import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'security_models.dart';
import 'security_store.dart';
import 'unlock_animation.dart';

class LauncherSecurityGate extends StatefulWidget {
  const LauncherSecurityGate({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<LauncherSecurityGate> createState() => _LauncherSecurityGateState();
}

class _LauncherSecurityGateState extends State<LauncherSecurityGate> {
  final store = LauncherSecurityStore.instance;
  final auth = LocalAuthentication();

  LauncherSecurityConfig? config;
  UnlockVisualState visualState = UnlockVisualState.scanning;
  bool unlocked = false;
  bool busy = true;
  bool showBoot = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await store.load();
    if (!mounted) return;
    setState(() {
      config = c;
      busy = false;
    });

    if (!c.enabled) {
      setState(() => unlocked = true);
      return;
    }

    await Future<void>.delayed(
      const Duration(milliseconds: 1450),
    );

    if (!mounted) return;
    setState(() => showBoot = false);
    await _unlock();
  }

  Future<void> _unlock() async {
    final c = config;
    if (c == null) return;

    setState(() {
      error = null;
      visualState = UnlockVisualState.scanning;
    });

    if (c.unlockMethod == UnlockMethod.password) {
      return;
    }

    try {
      final available = await auth.getAvailableBiometrics();
      final canUse = available.isNotEmpty || await auth.isDeviceSupported();
      if (!canUse) {
        setState(() => error = 'No supported biometric is enrolled.');
        return;
      }

      final ok = await auth.authenticate(
        localizedReason: c.unlockMethod == UnlockMethod.face
            ? 'Use your face to unlock ExclipseOS'
            : 'Use your fingerprint to unlock ExclipseOS',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );

      if (!mounted) return;

      setState(() {
        visualState =
            ok ? UnlockVisualState.success : UnlockVisualState.denied;
      });

      if (ok) {
        await Future<void>.delayed(const Duration(milliseconds: 520));
        if (mounted) setState(() => unlocked = true);
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (mounted) setState(() => visualState = UnlockVisualState.scanning);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        visualState = UnlockVisualState.denied;
        error = 'Authentication was cancelled or denied.';
      });
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) setState(() => visualState = UnlockVisualState.scanning);
    }
  }

  Future<void> _checkPassword(String value) async {
    if (value.isEmpty) return;
    final ok = await store.verifyPassword(value);
    if (!mounted) return;

    setState(() {
      visualState =
          ok ? UnlockVisualState.success : UnlockVisualState.denied;
      error = ok ? null : 'Incorrect ExclipseOS password';
    });

    if (ok) {
      await Future<void>.delayed(const Duration(milliseconds: 520));
      if (mounted) setState(() => unlocked = true);
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (mounted) setState(() => visualState = UnlockVisualState.scanning);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (busy || config == null) return const _BootSplash(style: BootAnimationStyle.eclipseBloom);
    if (unlocked) return widget.child;
    if (showBoot) return _BootSplash(style: config!.bootAnimation);

    final c = config!;
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _AmbientEclipse(),
          SafeArea(
            child: Center(
              child: c.unlockMethod == UnlockMethod.password
                  ? _PasswordUnlock(
                      style: c.passwordStyle,
                      state: visualState,
                      error: error,
                      onSubmit: _checkPassword,
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UnlockAnimation(
                          method: c.unlockMethod,
                          style: c.unlockMethod == UnlockMethod.face
                              ? c.faceStyle
                              : c.fingerprintStyle,
                          location: c.fingerprintLocation,
                          state: visualState,
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            error!,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                        const SizedBox(height: 30),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              visualState = UnlockVisualState.scanning;
                            });
                            if (c.unlockMethod != UnlockMethod.password) {
                              _unlock();
                            }
                          },
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PasswordUnlock extends StatefulWidget {
  const _PasswordUnlock({
    required this.style,
    required this.state,
    required this.error,
    required this.onSubmit,
  });

  final PasswordAnimationStyle style;
  final UnlockVisualState state;
  final String? error;
  final Future<void> Function(String) onSubmit;

  @override
  State<_PasswordUnlock> createState() => _PasswordUnlockState();
}

class _PasswordUnlockState extends State<_PasswordUnlock> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        UnlockAnimation(
          method: UnlockMethod.password,
          style: widget.style,
          location: FingerprintLocation.screen,
          state: widget.state,
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: 280,
          child: TextField(
            controller: controller,
            obscureText: true,
            textAlign: TextAlign.center,
            onSubmitted: widget.onSubmit,
            decoration: InputDecoration(
              hintText: 'ExclipseOS password',
              filled: true,
              fillColor: Colors.white.withAlpha(16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(color: Colors.white.withAlpha(30)),
              ),
            ),
          ),
        ),
        if (widget.error != null) ...[
          const SizedBox(height: 10),
          Text(
            widget.error!,
            style: const TextStyle(color: Colors.redAccent),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => widget.onSubmit(controller.text),
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}

class _BootSplash extends StatefulWidget {
  const _BootSplash({required this.style});
  final BootAnimationStyle style;

  @override
  State<_BootSplash> createState() => _BootSplashState();
}


class _BootSplashState extends State<_BootSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF020204),
        body: Stack(fit: StackFit.expand, children: <Widget>[
          Center(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: controller,
                builder: (_, __) => CustomPaint(
                  size: const Size(250, 250),
                  painter: _BootPainter(style: widget.style, t: controller.value),
                ),
              ),
            ),
          ),
          // eclipse mark + wordmark
          Center(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: controller,
                builder: (_, __) => CustomPaint(size: const Size(190, 190), painter: _BootLogoPainter(controller.value)),
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0, .52),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset(0, (1 - v) * 14),
                  child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                    const Text('E X C L I P S E', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w300, letterSpacing: 6, decoration: TextDecoration.none)),
                    const SizedBox(height: 6),
                    Text('O S', style: TextStyle(color: Colors.white.withAlpha(130), fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 8, decoration: TextDecoration.none)),
                  ]),
                ),
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0, .86),
            child: AnimatedBuilder(
              animation: controller,
              builder: (_, __) => Container(
                width: 120,
                height: 3,
                decoration: BoxDecoration(color: Colors.white.withAlpha(26), borderRadius: BorderRadius.circular(2)),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(widthFactor: .25 + .75 * Curves.easeInOut.transform(controller.value), child: Container(decoration: BoxDecoration(color: Colors.white.withAlpha(210), borderRadius: BorderRadius.circular(2)))),
              ),
            ),
          ),
        ]),
      );
}

/// Total-eclipse logo: a black disc with a glowing corona that breathes, and one bright diamond-ring point orbiting it.
class _BootLogoPainter extends CustomPainter {
  _BootLogoPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width * .24;
    final pulse = .5 + .5 * math.sin(t * math.pi * 2);
    // corona
    canvas.drawCircle(
      c,
      r * (2.1 + .18 * pulse),
      Paint()..shader = RadialGradient(colors: <Color>[Colors.transparent, const Color(0xFFBFD7FF).withAlpha((90 + 60 * pulse).round()), const Color(0xFF5B7CFF).withAlpha(34), Colors.transparent], stops: const <double>[.42, .5, .72, 1]).createShader(Rect.fromCircle(center: c, radius: r * 2.3)),
    );
    // rays
    final ray = Paint()..strokeCap = StrokeCap.round..strokeWidth = 1.3;
    for (var i = 0; i < 48; i++) {
      final a = i / 48 * math.pi * 2;
      final len = r * (.18 + .42 * (.5 + .5 * math.sin(i * 2.7 + t * math.pi * 4)));
      ray.color = Colors.white.withAlpha((50 + 70 * pulse).round());
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r * 1.06), c + Offset(math.cos(a), math.sin(a)) * (r * 1.06 + len), ray);
    }
    // rim light + disc
    canvas.drawCircle(c, r * 1.04, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..color = Colors.white.withAlpha(235));
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF020204));
    // diamond-ring point travelling along the rim
    final a = t * math.pi * 2 - math.pi / 2;
    final p = c + Offset(math.cos(a), math.sin(a)) * (r * 1.04);
    canvas.drawCircle(p, 11, Paint()..shader = RadialGradient(colors: <Color>[Colors.white, Colors.white.withAlpha(0)]).createShader(Rect.fromCircle(center: p, radius: 11)));
    canvas.drawCircle(p, 2.6, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_BootLogoPainter o) => o.t != t;
}

class _BootPainter extends CustomPainter {
  _BootPainter({required this.style, required this.t});
  final BootAnimationStyle style;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 3;

    if (style == BootAnimationStyle.eclipseBloom) {
      canvas.drawCircle(c, 35 + t * 60, p..color = Colors.white.withAlpha(180));
      canvas.drawCircle(c, 28 + t * 35, p..color = Colors.white.withAlpha(80));
    } else if (style == BootAnimationStyle.liquidTunnel) {
      for (int i = 0; i < 7; i++) {
        final r = 22 + i * 15 + math.sin(t * math.pi * 2 + i) * 8;
        canvas.drawCircle(c, r, p..color = Colors.white.withAlpha(40 + i * 25));
      }
    } else if (style == BootAnimationStyle.particleOrbit) {
      for (int i = 0; i < 28; i++) {
        final a = t * math.pi * 2 + i * math.pi * 2 / 28;
        final r = 30 + (i % 5) * 15.0;
        canvas.drawCircle(
          Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r),
          2.5,
          p..style = PaintingStyle.fill..color = Colors.white.withAlpha(180),
        );
      }
    } else if (style == BootAnimationStyle.glassShatter) {
      for (int i = 0; i < 10; i++) {
        final a = i * math.pi * 2 / 10;
        final r = 40 + t * 80;
        canvas.drawLine(
          c,
          Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r),
          p..color = Colors.white.withAlpha(120),
        );
      }
    } else if (style == BootAnimationStyle.horizonSweep) {
      final y = size.height * t;
      canvas.drawLine(
        Offset(20, y),
        Offset(size.width - 20, y),
        p..color = Colors.white.withAlpha(170),
      );
      canvas.drawCircle(c, 46 + 10 * math.sin(t * math.pi * 2), p..color = Colors.white.withAlpha(80));
    } else {
      for (int i = 0; i < 40; i++) {
        final a = i * math.pi * 2 / 40;
        final r = 35 + ((i * 13) % 70) * t;
        canvas.drawCircle(
          Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r),
          1.8,
          p..style = PaintingStyle.fill..color = Colors.white.withAlpha(150),
        );
      }
    }

    final fill = Paint()..color = Colors.black;
    canvas.drawCircle(c, 28, fill);
    canvas.drawCircle(c + const Offset(7, -3), 24, fill);
    final text = TextPainter(
      text: const TextSpan(
        text: 'EXCLIPSEOS',
        style: TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 4,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset(c.dx - text.width / 2, c.dy + 72));
  }

  @override
  bool shouldRepaint(covariant _BootPainter old) => true;
}

class _AmbientEclipse extends StatelessWidget {
  const _AmbientEclipse();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.15,
            colors: [
              Colors.white.withAlpha(20),
              Colors.black,
            ],
          ),
        ),
      );
}
