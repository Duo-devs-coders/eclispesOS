import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/prefs.dart';
import 'glass_engine.dart';

export 'glass_engine.dart' show GlassEngine, GlassParams, GlassGovernor;

enum GlassLevel { hero, card, sheet }

Color _a(Color c, double o) => c.withAlpha((o.clamp(0.0, 1.0).toDouble() * 255).round());

/// ExclipseOS glass surface.
///  - Light:  blur + tint + painted rim light (no shader)
///  - Medium: real lens refraction + specular via a fragment shader on the live backdrop
///  - Ultra:  + chromatic dispersion, animated flow, touch lens
/// Falls back to the light look automatically when shaders are unsupported
/// (non-Impeller) or when the per-tier shader budget is used up.
class LiquidGlass extends StatefulWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.radius = 28,
    this.level = GlassLevel.hero,
    this.interactive = false,
    this.shadow = false,
    this.tint,
    this.params,
    this.forceTier,
  });

  final Widget child;
  final double radius;
  final GlassLevel level;
  final bool interactive;
  final bool shadow;

  /// Optional tint override (alpha is used as strength).
  final Color? tint;

  /// Optional params override (the settings preview uses this).
  final GlassParams? params;
  final GlassTier? forceTier;

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends State<LiquidGlass> with SingleTickerProviderStateMixin {
  late final AnimationController _press =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 160), reverseDuration: const Duration(milliseconds: 560));
  bool _holdsSlot = false;
  bool _holdsClock = false;
  Offset _touch = Offset.zero;

  @override
  void initState() {
    super.initState();
    GlassEngine.ready.addListener(_onReady);
  }

  void _onReady() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    GlassEngine.ready.removeListener(_onReady);
    if (_holdsSlot) GlassEngine.release();
    if (_holdsClock) GlassClock.release();
    _press.dispose();
    super.dispose();
  }

  bool _shaderWanted(GlassTier tier) {
    if (tier == GlassTier.light) return false;
    if (widget.level == GlassLevel.card && tier == GlassTier.medium) return false;
    return GlassEngine.shaderSupported && GlassEngine.program != null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) {
        final tier = widget.forceTier ?? Prefs.i.effectiveTier;
        final params = widget.params ?? GlassParams.fromPrefs(Prefs.i);
        final want = _shaderWanted(tier);
        if (want && !_holdsSlot) {
          _holdsSlot = GlassEngine.tryAcquire(tier);
        } else if (!want && _holdsSlot) {
          GlassEngine.release();
          _holdsSlot = false;
        }
        final useShader = want && _holdsSlot;

        final needsClock = useShader && tier == GlassTier.ultra && params.flow > .001;
        if (needsClock && !_holdsClock) {
          GlassClock.acquire();
          _holdsClock = true;
        } else if (!needsClock && _holdsClock) {
          GlassClock.release();
          _holdsClock = false;
        }

        final br = BorderRadius.circular(widget.radius);
        Widget glass = useShader ? _shaderGlass(context, tier, params, br) : _frostedGlass(tier, params, br);
        if (widget.shadow) {
          glass = CustomPaint(painter: _ShadowPainter(widget.radius), child: glass);
        }
        return glass;
      },
    );
  }

  // ───────── shader path ─────────
  Widget _shaderGlass(BuildContext context, GlassTier tier, GlassParams params, BorderRadius br) {
    final touchOn = widget.interactive && params.touchLens && tier != GlassTier.light;
    Widget build() {
      return AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[_press, GlassClock.time]),
        builder: (context, _) {
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final shader = GlassEngine.program!.fragmentShader();
          final ultra = tier == GlassTier.ultra && widget.level != GlassLevel.sheet;
          final tint = widget.tint ?? params.tintColor;
          final tintA = widget.tint != null ? widget.tint!.a : params.tint;
          var i = 2; // floats 0,1 are uSize (set by the engine)
          void f(double v) => shader.setFloat(i++, v);
          f(widget.radius * dpr);
          f(params.refraction * (widget.level == GlassLevel.sheet ? .6 : 1));
          f(params.bezel * dpr);
          f(tier != GlassTier.light && widget.level != GlassLevel.sheet ? params.dispersion : 0);
          f(params.specular);
          f(params.lightAngle);
          f(params.blur * dpr * (tier == GlassTier.ultra ? 1 : .8));
          f(tint.r);
          f(tint.g);
          f(tint.b);
          f(tintA);
          f(params.saturation);
          f(GlassClock.time.value);
          f(tier == GlassTier.ultra ? params.flow : 0);
          f(_touch.dx * dpr);
          f(_touch.dy * dpr);
          f(touchOn ? Curves.easeOut.transform(_press.value) : 0);
          f(ultra ? 1 : 0);
          f(dpr);
          f(params.curve);
          f(params.shade);
          f(params.magnify);
          return ClipRRect(
            borderRadius: br,
            clipBehavior: Clip.antiAlias,
            child: BackdropFilter(
              filter: ui.ImageFilter.shader(shader),
              child: CustomPaint(
                foregroundPainter: _RimPainter(widget.radius, params.lightAngle, params.specular * .55, false),
                child: widget.child,
              ),
            ),
          );
        },
      );
    }

    if (!touchOn) return build();
    return Listener(
      onPointerDown: (e) {
        _touch = e.localPosition;
        _press.forward();
      },
      onPointerMove: (e) {
        _touch = e.localPosition;
        if (mounted) setState(() {});
      },
      onPointerUp: (_) => _press.reverse(),
      onPointerCancel: (_) => _press.reverse(),
      // jelly: squashes while pressed, then wobbles back
      child: AnimatedBuilder(
        animation: _press,
        child: build(),
        builder: (context, ch) {
          final a = _press.value;
          final amt = _press.status == AnimationStatus.reverse ? 1 - Curves.elasticOut.transform((1 - a).clamp(0.0, 1.0).toDouble()) : a;
          return Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(1 - .04 * amt, 1 + .025 * amt, 1), child: ch);
        },
      ),
    );
  }

  // ───────── frosted (light) path ─────────
  Widget _frostedGlass(GlassTier tier, GlassParams params, BorderRadius br) {
    final sigma = (params.blur * 1.8 + 7).clamp(6.0, 26.0).toDouble();
    final tint = widget.tint ?? params.tintColor;
    final tintA = widget.tint != null ? widget.tint!.a : params.tint;
    final l = Offset(math.cos(params.lightAngle), -math.sin(params.lightAngle));
    return ClipRRect(
      borderRadius: br,
      clipBehavior: Clip.antiAlias,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.mirror),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(l.dx, l.dy),
              end: Alignment(-l.dx, -l.dy),
              colors: <Color>[
                _a(tint, tintA + .13),
                _a(tint, tintA + .05),
              ],
            ),
          ),
          child: CustomPaint(
            foregroundPainter: _RimPainter(widget.radius, params.lightAngle, params.specular, true),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Painted specular rim (used on top of both paths; stronger for the light path).
class _RimPainter extends CustomPainter {
  const _RimPainter(this.radius, this.angle, this.strength, this.inner);
  final double radius;
  final double angle;
  final double strength;
  final bool inner;

  @override
  bool? hitTest(Offset position) => false;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect.deflate(.6), Radius.circular(math.max(0.0, radius - .6)));
    final l = Offset(math.cos(angle), -math.sin(angle));
    final s = strength.clamp(0.0, 1.5).toDouble();
    final shader = LinearGradient(
      begin: Alignment(l.dx, l.dy),
      end: Alignment(-l.dx, -l.dy),
      colors: <Color>[
        _a(Colors.white, .85 * s),
        _a(Colors.white, .12 * s),
        _a(Colors.white, .02 * s),
        _a(Colors.white, .32 * s),
      ],
      stops: const <double>[0, .38, .62, 1],
    ).createShader(rect);
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = shader,
    );
    if (inner) {
      // soft inner glow on the lit side to fake the lens thickness
      final glow = LinearGradient(
        begin: Alignment(l.dx, l.dy),
        end: Alignment.center,
        colors: <Color>[_a(Colors.white, .16 * s), _a(Colors.white, 0)],
      ).createShader(rect);
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
      canvas.drawRRect(
        rr.deflate(1.2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..shader = glow,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RimPainter o) =>
      o.radius != radius || o.angle != angle || o.strength != strength || o.inner != inner;
}

/// Soft shadow that never paints inside the glass (so it isn't refracted).
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.radius);
  final double radius;

  @override
  bool? hitTest(Offset position) => false;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTWH(-80, -80, size.width + 160, size.height + 200)),
      Path()..addRRect(rr),
    );
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawRRect(
      rr.shift(const Offset(0, 8)).deflate(4),
      Paint()
        ..color = const Color(0x38000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ShadowPainter o) => o.radius != radius;
}
