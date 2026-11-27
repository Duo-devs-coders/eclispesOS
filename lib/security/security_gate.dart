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
        body: Center(
          child: AnimatedBuilder(
            animation: controller,
            builder: (_, __) => CustomPaint(
              size: const Size(250, 250),
              painter: _BootPainter(
                style: widget.style,
                t: controller.value,
              ),
            ),
          ),
        ),
      );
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
