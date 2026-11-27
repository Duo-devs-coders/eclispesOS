import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/prefs.dart';
import '../core/spring.dart';
import 'activity_views.dart';
import 'island_controller.dart';
import 'island_motion.dart';
import 'island_parts.dart';
import 'notification_hub.dart';

enum _M { idle, compact, alert, expanded }

/// iPhone-style Dynamic Island.
///  - idle: invisible (or a pill, if enabled) around the camera
///  - compact / alert banner / expanded card, all spring-morphed
///  - a second activity detaches as a small bubble that pinches off with a liquid neck
///    and hovers beside the island; with only one activity there is no bubble.
class DynamicIslandView extends StatefulWidget {
  const DynamicIslandView({super.key});

  @override
  State<DynamicIslandView> createState() => _DynamicIslandViewState();
}

class _DynamicIslandViewState extends State<DynamicIslandView> with TickerProviderStateMixin {
  final IslandController ctl = IslandController.i;
  late final SpringValue _w = SpringValue(this, 126);
  late final SpringValue _h = SpringValue(this, 37);
  late final SpringValue _r = SpringValue(this, 18.5);
  late final SpringValue _gap = SpringValue(this, 0);
  late final SpringValue _below = SpringValue(this, 0);
  late final SpringValue _appear = SpringValue(this, 0);
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  bool _expanded = false;
  String? _lastPrimary;
  IslandActivity? _shownPrimary;
  IslandActivity? _shownSecondary;
  double _sw = 400;
  double _targetW = 126;
  double _targetH = 37;
  _M _mode = _M.idle;

  @override
  void initState() {
    super.initState();
    ctl.addListener(_onChange);
    Prefs.i.addListener(_onChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sw = MediaQuery.sizeOf(context).width;
    _compute();
  }

  @override
  void dispose() {
    ctl.removeListener(_onChange);
    Prefs.i.removeListener(_onChange);
    _w.dispose();
    _h.dispose();
    _r.dispose();
    _gap.dispose();
    _below.dispose();
    _appear.dispose();
    _bob.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    _compute();
    setState(() {});
  }

  void _compute() {
    final s = Prefs.i.islandScale;
    final prim = ctl.primary;
    final sec = ctl.secondary;
    if (prim?.id != _lastPrimary) {
      if (!ctl.alerting) _expanded = false;
      _lastPrimary = prim?.id;
    }
    if (prim == null) _expanded = false;
    if (prim != null) _shownPrimary = prim;
    if (sec != null) _shownSecondary = sec;

    if (prim == null) {
      _mode = _M.idle;
    } else if (_expanded) {
      _mode = _M.expanded;
    } else if (ctl.alerting) {
      _mode = _M.alert;
    } else {
      _mode = _M.compact;
    }

    double w;
    double h;
    double r;
    switch (_mode) {
      case _M.idle:
        w = 126 * s;
        h = 37 * s;
        r = h / 2;
        break;
      case _M.compact:
        w = 196 * s;
        h = 37 * s;
        r = h / 2;
        break;
      case _M.alert:
        w = math.min(_sw - 24, 366.0);
        h = 78;
        r = 39;
        break;
      case _M.expanded:
        w = math.min(_sw - 16, 376.0);
        final k = prim?.kind;
        h = k == ActivityKind.media ? 190 : (k == ActivityKind.charging ? 124 : 172);
        r = 44;
        break;
    }
    _targetW = w;
    _targetH = h;
    _w.to(w, stiffness: IslandMotion.k(290), damping: IslandMotion.d(22, 290));
    _h.to(h, stiffness: IslandMotion.k(290), damping: IslandMotion.d(22, 290));
    _r.to(r, stiffness: IslandMotion.k(290), damping: IslandMotion.d(22, 290));
    _gap.to(sec != null ? IslandMotion.gap : 0, stiffness: IslandMotion.k(170), damping: IslandMotion.d(13, 170));
    _below.to((_mode == _M.alert || _mode == _M.expanded) ? 1 : 0, stiffness: IslandMotion.k(240), damping: IslandMotion.d(20, 240));
    _appear.to((prim != null || Prefs.i.islandIdle) ? 1 : 0, stiffness: IslandMotion.k(300), damping: IslandMotion.d(30, 300));

    if (sec != null && !_bob.isAnimating) _bob.repeat();
    if (sec == null && _gap.value < .02 && _bob.isAnimating) _bob.stop();
  }

  void _collapse() {
    _expanded = false;
    ctl.collapseAlert();
    _onChange();
  }

  void _expand() {
    Haptic.light();
    _expanded = true;
    ctl.collapseAlert();
    _onChange();
  }

  void _tap() {
    final prim = ctl.primary;
    if (prim == null) return;
    if (_mode == _M.alert && prim.notification != null) {
      NotificationHub.i.open(prim.notification!);
      ctl.dismiss(prim.id);
      return;
    }
    if (_mode == _M.compact || _mode == _M.alert) _expand();
  }

  @override
  Widget build(BuildContext context) {
    final listen = Listenable.merge(<Listenable>[
      _w.listenable,
      _h.listenable,
      _r.listenable,
      _gap.listenable,
      _below.listenable,
      _appear.listenable,
      _bob,
    ]);
    return Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, decoration: TextDecoration.none),
        child: Stack(fit: StackFit.expand, children: <Widget>[
          if (_expanded)
            Positioned.fill(
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _collapse, child: const SizedBox.expand()),
            ),
          AnimatedBuilder(animation: listen, builder: (context, _) => _island(context)),
        ]),
      ),
    );
  }

  Widget _island(BuildContext context) {
    final p = Prefs.i;
    final s = p.islandScale;
    final w = _w.value;
    final h = _h.value;
    final r = _r.value.clamp(0.0, h / 2);
    final appear = _appear.value.clamp(0.0, 1.0).toDouble();
    final left = (_sw - w) / 2 + p.islandOffsetX;
    final top = 6.0 + p.islandOffsetY;
    final island = Rect.fromLTWH(left, top, w, h);

    final r2 = 17.0 * s;
    final capR = h / 2;
    final capC = Offset(island.right - capR, island.center.dy);
    final g = _gap.value;
    final e = _below.value.clamp(0.0, 1.0).toDouble();
    final sideDist = capR + r2 + 8 * s;
    final bob = math.sin(_bob.value * 2 * math.pi) * 1.8 * s;
    final sideC = Offset(capC.dx + g * sideDist, capC.dy + bob);
    final belowC = Offset(island.right - 28 * s, island.bottom + r2 + 12 * s + bob);
    final bc = Offset.lerp(sideC, belowC, e)!;
    final popScale = ui_lerp(1.0, g.clamp(0.0, 1.0).toDouble(), e);
    final bubbleR = r2 * popScale;
    final hasBubble = g > .02;

    final prim = _shownPrimary;
    final sec = _shownSecondary;

    return Stack(fit: StackFit.expand, children: <Widget>[
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _IslandPainter(
              island: island,
              radius: r,
              bubble: hasBubble ? bc : null,
              bubbleR: bubbleR,
              capC: capC,
              capR: capR,
              neck: e < .06 && r >= h / 2 - .6,
              alpha: appear,
              glass: p.islandGlass,
            ),
          ),
        ),
      ),
      if (appear > .03 && prim != null)
        Positioned(
          left: island.left,
          top: island.top,
          width: island.width,
          height: island.height,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            onLongPress: _mode == _M.expanded ? null : _expand,
            onVerticalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -180) {
                _collapse();
              } else if (v > 180 && _mode != _M.expanded) {
                _expand();
              }
            },
            child: Opacity(
              opacity: appear,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(r),
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minWidth: 0,
                  maxWidth: _targetW,
                  minHeight: 0,
                  maxHeight: _targetH,
                  child: SizedBox(
                    width: _targetW,
                    height: _targetH,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      reverseDuration: const Duration(milliseconds: 120),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: CurvedAnimation(parent: anim, curve: const Interval(.25, 1)),
                        child: ScaleTransition(scale: Tween<double>(begin: .92, end: 1).animate(anim), child: child),
                      ),
                      layoutBuilder: (cur, prev) => Stack(
                        alignment: Alignment.topCenter,
                        children: <Widget>[...prev, if (cur != null) cur],
                      ),
                      child: KeyedSubtree(key: ValueKey<String>('${_mode.name}-${prim.id}'), child: _content(prim)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (hasBubble && sec != null)
        Positioned(
          left: bc.dx - bubbleR,
          top: bc.dy - bubbleR,
          width: bubbleR * 2,
          height: bubbleR * 2,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: ctl.swapToSecondary,
            child: Opacity(
              opacity: ((g - .45) * 2).clamp(0.0, 1.0).toDouble(),
              child: Center(
                child: sec.progress >= 0 && sec.kind != ActivityKind.notification
                    ? RingProgress(value: sec.progress, size: bubbleR * 1.7, color: sec.accent, child: ActivityBadge(activity: sec, size: bubbleR * 1.0, circle: true))
                    : ActivityBadge(activity: sec, size: bubbleR * 1.35, circle: true),
              ),
            ),
          ),
        ),
    ]);
  }

  Widget _content(IslandActivity act) {
    switch (_mode) {
      case _M.idle:
      case _M.compact:
        return ActivityCompact(activity: act);
      case _M.alert:
        return ActivityAlert(activity: act);
      case _M.expanded:
        return ActivityExpanded(activity: act, onClose: _collapse);
    }
  }
}

double ui_lerp(double a, double b, double t) => a + (b - a) * t;

class _IslandPainter extends CustomPainter {
  _IslandPainter({
    required this.island,
    required this.radius,
    required this.bubble,
    required this.bubbleR,
    required this.capC,
    required this.capR,
    required this.neck,
    required this.alpha,
    required this.glass,
  });

  final Rect island;
  final double radius;
  final Offset? bubble;
  final double bubbleR;
  final Offset capC;
  final double capR;
  final bool neck;
  final double alpha;
  final bool glass;

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0.01) return;
    final fill = Paint()..color = Colors.black.withAlpha((alpha * 255).round());
    final rr = RRect.fromRectAndRadius(island, Radius.circular(radius));
    final b = bubble;
    final shadow = Colors.black.withAlpha(90);
    // shapes are filled separately: overlapping sub-paths could cancel out (winding)
    canvas.drawShadow(Path()..addRRect(rr), shadow, 6, false);
    canvas.drawRRect(rr, fill);
    if (b != null && bubbleR > .5) {
      final circle = Path()..addOval(Rect.fromCircle(center: b, radius: bubbleR));
      canvas.drawShadow(circle, shadow, 5, false);
      canvas.drawPath(circle, fill);
      if (neck) {
        final n = metaballPath(capC, capR, b, bubbleR);
        if (n != null) canvas.drawPath(n, fill);
      }
      if (glass) canvas.drawPath(circle, _rim(island.inflate(bubbleR * 2)));
    }
    if (glass) canvas.drawRRect(rr, _rim(island.inflate(bubbleR * 2)));
  }

  Paint _rim(Rect r) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[Colors.white.withAlpha(110), Colors.white.withAlpha(12), Colors.white.withAlpha(60)],
    ).createShader(r);

  @override
  bool shouldRepaint(covariant _IslandPainter o) => true;
}
