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
import 'control_cards.dart';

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
  late final SpringValue _dx = SpringValue(this, 0);
  late final SpringValue _dy = SpringValue(this, 0);
  late final SpringValue _swap = SpringValue(this, 0);
  IslandActivity? _swapOld;

  bool _expanded = false;
  String? _lastAlert;
  int _flipDir = 1;
  double _hAcc = 0;
  String? _lastPrimary;
  IslandActivity? _shownPrimary;
  IslandActivity? _shownSecondary;
  double _sw = 400;
  double _targetW = 126;
  double _cScale = 1;
  bool _fanned = false;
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
    _dx.dispose();
    _dy.dispose();
    _swap.dispose();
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
      if (!ctl.alerting) _expanded = prim?.kind == ActivityKind.control;
      _lastPrimary = prim?.id;
    }
    if (prim == null) _expanded = false;
    if (prim != null) _shownPrimary = prim;
    if (sec != null) _shownSecondary = sec;

    if (prim == null) {
      _mode = _M.idle;
    } else if (_expanded) {
      _mode = _M.expanded;
    } else {
      _mode = _M.compact;
    }
    final alertChanged = ctl.alertId != null && ctl.alertId != _lastAlert;
    _lastAlert = ctl.alertId;

    final kc = Prefs.i.islandClosedScale;
    final ko = Prefs.i.islandOpenScale;
    final all = ctl.visible.take(4).toList();
    if (_mode != _M.expanded || all.length < 2) _fanned = false;
    double w;
    double h;
    double r;
    switch (_mode) {
      case _M.idle:
        w = 126 * s * kc;
        h = 37 * s * kc;
        r = h / 2;
        _cScale = kc;
        break;
      case _M.compact:
        w = 160 * s * kc;
        h = 40 * s * kc;
        r = h / 2;
        _cScale = kc;
        break;
      case _M.alert:
        w = math.min(_sw - 16, 366.0 * kc);
        h = 78 * kc;
        r = h / 2;
        _cScale = kc;
        break;
      case _M.expanded:
        final bw = math.min(_sw - 16, 376.0);
        var bh = _cardH(prim);
        if (_fanned) {
          bh = 0;
          for (final a in all) {
            bh += _cardH(a) + 10;
          }
          bh -= 10;
        }
        _cScale = math.min(ko, (_sw - 16) / bw);
        w = bw * _cScale;
        h = bh * _cScale;
        r = _fanned ? 38 * _cScale : 44 * _cScale;
        break;
    }
    _targetW = w;
    _targetH = h;
    if (alertChanged && _mode == _M.compact) {
      // a new notification makes the same pill swell and settle: a liquid "pop" instead of a banner
      _w.jump(_w.value * 1.14);
      _h.jump(_h.value * 1.22);
    }
    _w.to(w, stiffness: IslandMotion.k(340), damping: IslandMotion.d(21, 340));
    _h.to(h, stiffness: IslandMotion.k(260), damping: IslandMotion.d(17, 260));
    _r.to(r, stiffness: IslandMotion.k(290), damping: IslandMotion.d(22, 290));
    _gap.to(sec != null ? IslandMotion.gap : 0, stiffness: IslandMotion.k(220), damping: IslandMotion.d(26, 220));
    _below.to((_mode == _M.alert || _mode == _M.expanded) ? 1 : 0, stiffness: IslandMotion.k(240), damping: IslandMotion.d(20, 240));
    _appear.to((prim != null || Prefs.i.islandIdle) ? 1 : 0, stiffness: IslandMotion.k(300), damping: IslandMotion.d(30, 300));

  }

  double _cardH(IslandActivity? a) {
    final k = a?.kind;
    return k == ActivityKind.media ? 190.0 : (k == ActivityKind.charging ? 124.0 : (k == ActivityKind.control ? ControlsPanel.heightFor(a?.id ?? 'ctl') : 172.0));
  }

  void _collapse() {
    _fanned = false;
    _expanded = false;
    ctl.collapseAlert();
    _onChange();
  }

  void _expand() {
    Haptic.light();
    _fanned = false;
    _expanded = true;
    ctl.collapseAlert();
    _onChange();
  }

  void _springBack() {
    _dx.to(0, stiffness: IslandMotion.k(260), damping: IslandMotion.d(19, 260));
    _dy.to(0, stiffness: IslandMotion.k(260), damping: IslandMotion.d(19, 260));
  }

  void _hUpdate(DragUpdateDetails d) {
    if (_mode == _M.expanded) {
      _hAcc += d.delta.dx;
      _dx.jump((_hAcc * .35).clamp(-34.0, 34.0).toDouble());
      return;
    }
    _dx.jump((_dx.value + d.delta.dx * .8).clamp(-90.0, 90.0).toDouble());
  }

  void _hEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_mode == _M.expanded) {
      // one swipe flips to the next notification; dragging down shows them all
      if (!_fanned && ctl.visible.length > 1 && (_hAcc.abs() > 38 || v.abs() > 420)) {
        _flipDir = (_hAcc != 0 ? _hAcc : v) < 0 ? 1 : -1;
        ctl.cycle(_flipDir);
      }
      _hAcc = 0;
      _springBack();
      return;
    }
    if (ctl.secondary != null && (_dx.value.abs() > 16 || v.abs() > 350)) {
      _doSwap();
    } else if (ctl.secondary == null && ctl.primary != null && (_dx.value.abs() > 44 || v.abs() > 600)) {
      // like iOS: swiping a lone activity away sends the island back to its idle pill
      Haptic.light();
      ctl.dismiss(ctl.primary!.id);
    }
    _springBack();
  }

  void _vUpdate(DragUpdateDetails d) {
    final lo = _mode == _M.expanded ? -40.0 : 0.0;
    _dy.jump((_dy.value + d.delta.dy * .6).clamp(lo, 46.0).toDouble());
  }

  void _vEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final down = v > 180 || _dy.value > 18;
    final up = v < -180 || _dy.value < -22;
    final multi = ctl.visible.length > 1;
    if (_mode == _M.expanded) {
      if (down && multi && !_fanned) {
        Haptic.light();
        _fanned = true;
        _onChange();
      } else if (up) {
        if (_fanned) {
          _fanned = false;
          _onChange();
        } else {
          _collapse();
        }
      }
    } else if (down) {
      _expand();
    }
    _springBack();
  }

  void _doSwap() {
    final old = ctl.primary;
    if (old == null || ctl.secondary == null) return;
    _swapOld = old;
    ctl.swapToSecondary();
    _swap.jump(1);
    _swap.to(0, stiffness: IslandMotion.k(150), damping: IslandMotion.d(14, 150));
  }

  DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);

  void _tap() {
    final prim = ctl.primary;
    if (prim == null) return;
    final now = DateTime.now();
    final dbl = now.difference(_lastTap).inMilliseconds < 320;
    _lastTap = now;
    // double tap = open the app the activity came from (first tap already expanded it)
    if (dbl && prim.notification != null) {
      Haptic.medium();
      NotificationHub.i.open(prim.notification!);
      ctl.dismiss(prim.id);
      _collapse();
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
      _dx.listenable,
      _dy.listenable,
      _swap.listenable,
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
    final w = math.max(0.0, _w.value);
    final h = math.max(1.0, _h.value);
    final r = _r.value.clamp(0.0, h / 2).toDouble();
    final appear = _appear.value.clamp(0.0, 1.0).toDouble();
    final left = (_sw - w) / 2 + p.islandOffsetX;
    final top = 6.0 + p.islandOffsetY;
    final island = Rect.fromLTWH(left, top, w, h);

    final r2 = 20.0 * s * Prefs.i.islandClosedScale; // the bubble is exactly as tall as the pill
    final capR = h / 2;
    final capC = Offset(island.right - capR, island.center.dy);
    final g = _gap.value;
    final e = _below.value.clamp(0.0, 1.0).toDouble();
    final sideDist = capR + r2 + 8 * s;
    const bob = 0.0; // the second bubble sits still: no hovering
    final sideC = Offset(capC.dx + g * sideDist, capC.dy + bob);
    final belowC = Offset(island.right - 28 * s, island.bottom + r2 + 12 * s + bob);
    final bc = Offset.lerp(sideC, belowC, e)!;
    final popScale = ui_lerp(1.0, g.clamp(0.0, 1.0).toDouble(), e);
    final bubbleR = r2 * popScale;
    final hasBubble = g > .02;
    final k = _swap.value.clamp(0.0, 1.2).toDouble();
    final swapping = k > .01 && hasBubble;
    final bubbleRect = Rect.fromCircle(center: bc, radius: bubbleR);
    final mainRect = swapping ? Rect.lerp(island, bubbleRect, k.clamp(0.0, 1.0).toDouble())! : island;
    final bubRect = swapping ? Rect.lerp(bubbleRect, island, k.clamp(0.0, 1.0).toDouble())! : bubbleRect;
    final mainR = swapping ? math.min(r, math.min(mainRect.width, mainRect.height) / 2) : r;

    final prim = _shownPrimary;
    final sec = _shownSecondary;

    return Transform.translate(
      offset: Offset(_dx.value, _dy.value),
      child: Stack(fit: StackFit.expand, children: <Widget>[
      if (hasBubble && _mode == _M.compact)
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _BracketPainter(left: math.min(mainRect.left, bubRect.left), right: math.max(mainRect.right, bubRect.right), cy: island.center.dy, h: island.height, opacity: g.clamp(0.0, 1.0).toDouble())),
          ),
        ),
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _IslandPainter(
              island: mainRect,
              radius: mainR,
              bubble: hasBubble ? (swapping ? bubRect.center : bc) : null,
              bubbleRect: bubRect,
              peek: (_mode == _M.expanded && !_fanned && ctl.visible.length > 1) ? math.min(2, ctl.visible.length - 1) : 0,
              accent: (prim?.accent ?? Colors.white),
              bubbleR: swapping ? math.min(bubRect.width, bubRect.height) / 2 : bubbleR,
              capC: swapping ? Offset(mainRect.right - mainRect.height / 2, mainRect.center.dy) : capC,
              capR: swapping ? mainRect.height / 2 : capR,
              neck: swapping ? e < .06 : (e < .06 && r >= h / 2 - .6),
              alpha: appear,
              glass: p.islandGlass,
            ),
          ),
        ),
      ),
      if (appear > .03 && prim != null)
        Positioned(
          left: mainRect.left,
          top: mainRect.top,
          width: mainRect.width,
          height: mainRect.height,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            onLongPress: _mode == _M.expanded ? null : _expand,
            onHorizontalDragUpdate: _hUpdate,
            onHorizontalDragEnd: _hEnd,
            onVerticalDragUpdate: _vUpdate,
            onVerticalDragEnd: _vEnd,
            onVerticalDragCancel: _springBack,
            onHorizontalDragCancel: _springBack,
            child: Opacity(
              opacity: swapping ? (1 - k).clamp(0.0, 1.0).toDouble() * appear : appear,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(mainR),
                child: OverflowBox(
                  alignment: Alignment.center,
                  minWidth: 0,
                  maxWidth: _targetW,
                  minHeight: 0,
                  maxHeight: _targetH,
                  child: SizedBox(
                    width: _targetW,
                    height: _targetH,
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(
                        width: _targetW / _cScale,
                        height: _targetH / _cScale,
                        child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      reverseDuration: const Duration(milliseconds: 120),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: CurvedAnimation(parent: anim, curve: const Interval(.25, 1)),
                        child: SlideTransition(
                          position: Tween<Offset>(begin: Offset(_mode == _M.expanded ? .35 * _flipDir : 0, 0), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                          child: ScaleTransition(scale: Tween<double>(begin: .92, end: 1).animate(anim), child: child),
                        ),
                      ),
                      layoutBuilder: (cur, prev) => Stack(
                        alignment: Alignment.center,
                        children: <Widget>[...prev, if (cur != null) cur],
                      ),
                      child: KeyedSubtree(key: ValueKey<String>('${_mode.name}-${prim.id}-$_fanned'), child: _content(prim)),
                    ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (hasBubble && sec != null)
        Positioned(
          left: bubRect.left,
          top: bubRect.top,
          width: bubRect.width,
          height: bubRect.height,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _mode == _M.expanded ? _doSwap() : _expand(),
            onHorizontalDragUpdate: _hUpdate,
            onHorizontalDragEnd: _hEnd,
            child: Opacity(
              opacity: ((g - .45) * 2).clamp(0.0, 1.0).toDouble(),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(math.min(bubRect.width, bubRect.height) / 2),
                child: Stack(alignment: Alignment.center, fit: StackFit.expand, children: <Widget>[
                  if (swapping && _swapOld != null)
                    Opacity(
                      opacity: k.clamp(0.0, 1.0).toDouble(),
                      child: OverflowBox(alignment: Alignment.center, minWidth: 0, minHeight: 0, maxWidth: 160 * s, maxHeight: 40 * s, child: SizedBox(width: 160 * s, height: 40 * s, child: ActivityCompact(activity: _swapOld!))),
                    ),
                  Opacity(
                    opacity: swapping ? (1 - k).clamp(0.0, 1.0).toDouble() : 1,
                    child: Align(
                      alignment: Alignment.center,
                      child: sec.progress >= 0 && sec.kind != ActivityKind.notification
                          ? RingProgress(value: sec.progress, size: bubbleR * 1.7, color: sec.accent, child: ActivityBadge(activity: sec, size: bubbleR * 1.0, circle: true))
                          : ActivityBadge(activity: sec, size: bubbleR * 1.35, circle: true),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
    ]),
    );
  }

  Widget _content(IslandActivity act) {
    switch (_mode) {
      case _M.idle:
      case _M.compact:
        return ActivityCompact(activity: act);
      case _M.alert:
        return ActivityAlert(activity: act);
      case _M.expanded:
        if (_fanned) {
          final all = ctl.visible.take(4).toList();
          return Column(children: <Widget>[
            for (var i = 0; i < all.length; i++) ...<Widget>[
              if (i > 0) Container(height: 10, alignment: Alignment.center, child: Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 22), color: Colors.white.withAlpha(30))),
              SizedBox(height: _cardH(all[i]), child: ActivityExpanded(activity: all[i], onClose: _collapse)),
            ],
          ]);
        }
        return ActivityExpanded(activity: act, onClose: _collapse);
    }
  }
}

double ui_lerp(double a, double b, double t) => a + (b - a) * t;

/// The thin "( )" arcs around the pill and its bubble, as in the reference.
class _BracketPainter extends CustomPainter {
  _BracketPainter({required this.left, required this.right, required this.cy, required this.h, required this.opacity});
  final double left;
  final double right;
  final double cy;
  final double h;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2
      ..color = Colors.black.withAlpha((235 * opacity).round());
    final hh = h * .62;
    const out = 9.0;
    final l = Path()
      ..moveTo(left - 4, cy - hh)
      ..quadraticBezierTo(left - out - 4, cy, left - 4, cy + hh);
    final r = Path()
      ..moveTo(right + 4, cy - hh)
      ..quadraticBezierTo(right + out + 4, cy, right + 4, cy + hh);
    canvas.drawPath(l, p);
    canvas.drawPath(r, p);
  }

  @override
  bool shouldRepaint(_BracketPainter o) => o.left != left || o.right != right || o.cy != cy || o.h != h || o.opacity != opacity;
}

class _IslandPainter extends CustomPainter {
  _IslandPainter({
    required this.island,
    required this.radius,
    required this.bubble,
    required this.bubbleR,
    required this.bubbleRect,
    required this.peek,
    required this.accent,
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
  final Rect bubbleRect;
  final int peek;
  final Color accent;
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
    // soft accent glow under bigger states
    if (island.height > 60) {
      canvas.drawRRect(rr.inflate(1), Paint()..color = accent.withAlpha((alpha * 46).round())..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
    }
    // cards stacked behind the main one (more notifications waiting)
    for (var k = peek; k >= 1; k--) {
      final r2 = RRect.fromLTRBR(island.left + 16.0 * k, island.bottom - 34, island.right - 16.0 * k, island.bottom + 9.0 * k, Radius.circular(radius * .8));
      canvas.drawRRect(r2, Paint()..color = Color.lerp(Colors.black, const Color(0xFF2A2A2E), k * .35)!.withAlpha((alpha * 255).round()));
      canvas.drawRRect(r2.deflate(.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Colors.white.withAlpha(26));
    }
    // shapes are filled separately: overlapping sub-paths could cancel out (winding)
    canvas.drawShadow(Path()..addRRect(rr), shadow, 6, false);
    canvas.drawRRect(rr, fill);
    canvas.drawRRect(rr, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Colors.white.withAlpha((alpha * 20).round()), Colors.transparent]).createShader(island));
    if (b != null && bubbleR > .5) {
      final circle = Path()..addRRect(RRect.fromRectAndRadius(bubbleRect, Radius.circular(math.min(bubbleRect.width, bubbleRect.height) / 2)));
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
