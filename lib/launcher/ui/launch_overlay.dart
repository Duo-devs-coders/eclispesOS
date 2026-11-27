import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';
import 'app_icon.dart';

class _Overshoot extends Curve {
  const _Overshoot(this.s);
  final double s;
  @override
  double transformInternal(double t) {
    final u = t - 1;
    return u * u * ((s + 1) * u + s) + 1;
  }
}

/// App-open animation layer. Call [launch] with the app and the icon's global rect.
/// Style, speed, bounce and corner radius come from [Prefs]. Reverses when the launcher resumes.
class LaunchOverlay extends StatefulWidget {
  const LaunchOverlay({super.key, required this.lifecycle});
  final Stream<String> lifecycle;

  @override
  State<LaunchOverlay> createState() => LaunchOverlayState();
}

class LaunchOverlayState extends State<LaunchOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  StreamSubscription<String>? _sub;
  LauncherApp? _app;
  Rect _from = Rect.zero;
  AppOpenStyle _style = AppOpenStyle.zoom;
  bool _active = false;
  bool _launched = false;
  bool _sawPause = false;
  Timer? _fallback;
  double _bounce = .3;

  @override
  void initState() {
    super.initState();
    _sub = widget.lifecycle.listen(_onLifecycle);
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _sub?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _onLifecycle(String e) {
    if (!_active) return;
    if (e == 'paused') {
      _sawPause = true;
      _fallback?.cancel();
    } else if (e == 'resumed' || e == 'home') {
      if (_sawPause || _launched) _close();
    }
  }

  Duration get _dur => Duration(milliseconds: (380 / Prefs.i.openSpeed.clamp(.4, 2.5).toDouble() * Prefs.i.motionScale.clamp(.01, 1.5).toDouble()).round().clamp(1, 2000));

  Future<void> launch(LauncherApp app, Rect from) async {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final style = Prefs.i.openStyle;
    Prefs.i.bumpUsage(app.packageName);
    if (style == AppOpenStyle.none || Prefs.i.motionScale <= 0.01) {
      await Native.launch(app.packageName, anim: 'none', from: from, dpr: dpr);
      return;
    }
    if (style == AppOpenStyle.system) {
      await Native.launch(app.packageName, anim: 'scale', from: from, dpr: dpr);
      return;
    }
    if (_active) return;
    _app = app;
    _from = from.isEmpty ? Rect.fromCenter(center: MediaQuery.sizeOf(context).center(Offset.zero), width: 60, height: 60) : from;
    _style = style;
    _bounce = Prefs.i.openBounce;
    _launched = false;
    _sawPause = false;
    setState(() => _active = true);
    _c.duration = _dur;
    _c.value = 0;
    final fwd = _c.forward();
    final delay = Duration(milliseconds: (_dur.inMilliseconds * .55).round());
    Future<void>.delayed(delay, () async {
      if (!mounted || !_active || _launched) return;
      _launched = true;
      await Native.launch(app.packageName, anim: 'none', from: from, dpr: dpr);
    });
    await fwd.orCancel.catchError((_) {});
    _fallback?.cancel();
    _fallback = Timer(const Duration(milliseconds: 1800), () {
      if (_active && !_sawPause) _close();
    });
  }

  Future<void> _close() async {
    _fallback?.cancel();
    if (!_active) return;
    if (!Prefs.i.closeAnimation) {
      _c.value = 0;
      if (mounted) setState(() => _active = false);
      return;
    }
    _c.duration = Duration(milliseconds: (_dur.inMilliseconds * .85).round());
    await _c.reverse().orCancel.catchError((_) {});
    if (mounted) setState(() => _active = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_active || _app == null) return const SizedBox.shrink();
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final app = _app!;
    final base = Color.lerp(app.accent, const Color(0xFF0B0B10), .62)!;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value.clamp(0.0, 1.0).toDouble();
          final e = (_c.status == AnimationStatus.reverse ? Curves.easeInCubic.transform(t) : _Overshoot(_bounce * 2.2).transform(t));
          final fade = Curves.easeOut.transform((t * 1.6).clamp(0.0, 1.0).toDouble());
          final iconFade = (1 - Curves.easeIn.transform((t * 1.8).clamp(0.0, 1.0).toDouble()));
          Rect r;
          double radius;
          switch (_style) {
            case AppOpenStyle.bloom:
              final maxR = math.sqrt(screen.width * screen.width + screen.height * screen.height);
              final rad = Rect.lerp(Rect.fromCircle(center: _from.center, radius: _from.shortestSide / 2), Rect.fromCircle(center: _from.center, radius: maxR), Curves.easeInOutCubic.transform(t))!;
              return Stack(children: <Widget>[
                Positioned.fill(
                  child: ClipPath(
                    clipper: _CircleClip(rad),
                    child: ColoredBox(color: base),
                  ),
                ),
                Positioned(left: _from.left, top: _from.top, width: _from.width, height: _from.height, child: Opacity(opacity: iconFade, child: AppIcon(app: app, size: _from.shortestSide))),
              ]);
            case AppOpenStyle.rise:
              final top = _from.top + (0 - _from.top) * e;
              r = Rect.fromLTRB(math.max(0.0, _from.left * (1 - e)), top, math.min(screen.width, _from.right + (screen.width - _from.right) * e), screen.height * (.25 + .75 * e) + _from.height * (1 - e));
              radius = Prefs.i.openCorner * (1 - t * .6);
              break;
            case AppOpenStyle.fade:
              return Opacity(
                opacity: fade,
                child: Container(
                  color: base,
                  alignment: Alignment.center,
                  child: Transform.scale(scale: .6 + .5 * t, child: Opacity(opacity: iconFade, child: AppIcon(app: app, size: 84))),
                ),
              );
            default:
              r = Rect.lerp(_from, screen, e)!.intersect(screen);
              radius = Prefs.i.openCorner * (1 - t) + 8;
          }
          if (r.isEmpty) r = _from;
          final iconSize = Rect.lerp(Rect.fromCenter(center: Offset.zero, width: _from.shortestSide, height: _from.shortestSide), Rect.fromCenter(center: Offset.zero, width: 96, height: 96), t)!.width;
          return Stack(children: <Widget>[
            Positioned.fromRect(
              rect: r,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Container(
                  decoration: BoxDecoration(color: Color.lerp(app.accent.withAlpha(230), base, fade)),
                  alignment: Alignment.center,
                  child: Opacity(opacity: iconFade, child: AppIcon(app: app, size: iconSize, shadow: false)),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _CircleClip extends CustomClipper<Path> {
  _CircleClip(this.rect);
  final Rect rect;
  @override
  Path getClip(Size size) => Path()..addOval(rect);
  @override
  bool shouldReclip(covariant _CircleClip old) => old.rect != rect;
}
