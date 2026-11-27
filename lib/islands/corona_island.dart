import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../core/haptics.dart';
import '../core/prefs.dart';
import '../core/spring.dart';
import '../glass/liquid_glass.dart';
import 'activity_views.dart';
import 'island_controller.dart';
import 'island_motion.dart';
import 'island_parts.dart';
import 'notification_list.dart';
import 'notification_hub.dart';

/// "Corona": an eclipse ring around the camera cutout.
///  - a notification ignites the ring (a light arc sweeps around it like a solar corona);
///  - each live activity becomes a small satellite orbiting the ring (max two);
///  - the banner is a liquid droplet that falls from the ring, pinches off, and swells into a glass card;
///  - tapping the ring unrolls the full notification list.
class CoronaIslandView extends StatefulWidget {
  const CoronaIslandView({super.key});

  @override
  State<CoronaIslandView> createState() => _CoronaIslandViewState();
}

class _CoronaIslandViewState extends State<CoronaIslandView> with TickerProviderStateMixin {
  final IslandController ctl = IslandController.i;
  late final SpringValue _glow = SpringValue(this, 0);
  late final SpringValue _card = SpringValue(this, 0);
  late final SpringValue _open = SpringValue(this, 0);
  late final Ticker _ticker = createTicker(_tick);
  final ValueNotifier<double> _phase = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  double _speed = 0;
  bool _panel = false;
  IslandActivity? _shown;
  IslandActivity? _shownSecond;

  @override
  void initState() {
    super.initState();
    ctl.addListener(_onChange);
    Prefs.i.addListener(_onChange);
    _sync();
  }

  @override
  void dispose() {
    ctl.removeListener(_onChange);
    Prefs.i.removeListener(_onChange);
    _ticker.dispose();
    _phase.dispose();
    _glow.dispose();
    _card.dispose();
    _open.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    _sync();
    setState(() {});
  }

  bool get _active => ctl.primary != null;

  void _sync() {
    final prim = ctl.primary;
    if (prim != null) _shown = prim;
    if (ctl.secondary != null) _shownSecond = ctl.secondary;
    _glow.to(_active ? 1 : (Prefs.i.islandIdle ? .22 : 0), stiffness: IslandMotion.k(120), damping: IslandMotion.d(14, 120));
    _card.to((ctl.alerting && !_panel) ? 1 : 0, stiffness: IslandMotion.k(150), damping: IslandMotion.d(11, 150));
    _open.to(_panel ? 1 : 0, stiffness: IslandMotion.k(240), damping: IslandMotion.d(23, 240));
    if ((_active || Prefs.i.islandIdle) && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = _last == Duration.zero ? 0.016 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final target = ctl.alerting ? .6 : (_active ? .09 : (Prefs.i.islandIdle ? .03 : 0.0));
    _speed += (target - _speed) * math.min(1.0, dt * 3.5);
    _phase.value += _speed * dt;
    if (!_active && !Prefs.i.islandIdle && _glow.value < .01 && _speed < .002) _ticker.stop();
  }

  void _openPanel() {
    Haptic.light();
    _panel = true;
    ctl.collapseAlert();
    _sync();
    setState(() {});
  }

  void _closePanel() {
    _panel = false;
    _sync();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final p = Prefs.i;
    final s = p.islandScale;
    final d = p.cutoutSize * s;
    final ringR = d / 2 + 4 * s;
    final c = Offset(size.width / 2 + p.islandOffsetX, 16.0 + p.islandOffsetY);

    final cardW = math.min(size.width - 32, 340.0);
    const cardH = 72.0;
    final cardTop = c.dy + ringR + 10;
    final cardLeft = (c.dx - cardW / 2).clamp(8.0, size.width - 8 - cardW);
    final cardRect = Rect.fromLTWH(cardLeft, cardTop, cardW, cardH);
    final dr = 9.0 * s;
    final dropRect = Rect.fromCircle(center: Offset(c.dx, c.dy + ringR + dr * .6), radius: dr);
    final panelW = size.width - 24;
    final panelH = math.min(size.height * .58, 500.0);
    final panelRect = Rect.fromLTWH(12, cardTop, panelW, panelH);

    final listen = Listenable.merge(<Listenable>[_glow.listenable, _card.listenable, _open.listenable, _phase]);
    return Material(
      type: MaterialType.transparency,
      child: Stack(fit: StackFit.expand, children: <Widget>[
        if (_panel)
          Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _closePanel, child: const SizedBox.expand())),
        AnimatedBuilder(
          animation: listen,
          builder: (context, _) {
            final k = _card.value;
            final kk = k.clamp(0.0, 1.0).toDouble();
            final op = _open.value.clamp(0.0, 1.0).toDouble();
            final glow = _glow.value.clamp(0.0, 1.0).toDouble();
            final prim = _shown;
            final accent = prim?.accent ?? const Color(0xFFFFB86B);

            final base = Rect.lerp(dropRect, cardRect, k)!;
            final rect = Rect.lerp(base, panelRect, op)!;
            final showSurface = (kk > .02 || op > .02);
            final glassOn = kk > .3 || op > .02;
            final inkOpacity = glassOn ? (1 - ((kk - .3) / .3)).clamp(0.0, 1.0).toDouble() : 1.0;
            final radius = op > .02
                ? _lerp(28, 32, op)
                : math.min(_lerp(rect.width / 2, 30, kk.clamp(0.0, 1.0).toDouble()), math.min(rect.width, rect.height) / 2);
            final neck = kk < .38 && op < .02 && showSurface;

            return Stack(fit: StackFit.expand, children: <Widget>[
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _CoronaPainter(
                      center: c,
                      ringR: ringR,
                      cutoutR: d / 2,
                      phase: _phase.value,
                      glow: glow,
                      accent: accent,
                      drop: neck ? rect : null,
                      ink: inkOpacity,
                      thick: 2.4 * s,
                    ),
                  ),
                ),
              ),
              // satellites
              ..._satellites(c, ringR, s, glow),
              // ring hit target
              Positioned(
                left: c.dx - 30,
                top: c.dy - 30,
                width: 60,
                height: 60,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _panel ? _closePanel() : _openPanel(),
                  child: const SizedBox.expand(),
                ),
              ),
              if (showSurface && glassOn)
                Positioned(
                  left: rect.left,
                  top: rect.top,
                  width: math.max(rect.width, 1.0),
                  height: math.max(rect.height, 1.0),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (op > .5) return;
                      final n = _shown?.notification;
                      if (n != null) {
                        IslandController.i.dismiss(_shown!.id);
                        // opening goes through the hub so real notifications fire their PendingIntent
                        _openPanelOrApp(n);
                      } else {
                        _openPanel();
                      }
                    },
                    onVerticalDragEnd: (dd) {
                      final v = dd.primaryVelocity ?? 0;
                      if (_panel && v < -200) _closePanel();
                      if (!_panel && v < -150) ctl.collapseAlert();
                    },
                    child: LiquidGlass(
                      radius: radius,
                      level: op > .1 ? GlassLevel.sheet : GlassLevel.hero,
                      shadow: true,
                      child: Stack(fit: StackFit.expand, children: <Widget>[
                        if (op < .6 && prim != null && kk > .62)
                          Opacity(
                            opacity: ((kk - .62) / .38).clamp(0.0, 1.0).toDouble() * (1 - op * 2).clamp(0.0, 1.0).toDouble(),
                            child: ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.center,
                                minWidth: 0,
                                maxWidth: cardW,
                                minHeight: 0,
                                maxHeight: cardH,
                                child: SizedBox(width: cardW, height: cardH, child: ActivityAlert(activity: prim)),
                              ),
                            ),
                          ),
                        if (op > .05)
                          Opacity(
                            opacity: ((op - .25) / .75).clamp(0.0, 1.0).toDouble(),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(radius),
                              child: OverflowBox(
                                alignment: Alignment.topCenter,
                                minWidth: 0,
                                maxWidth: panelW,
                                minHeight: 0,
                                maxHeight: panelH,
                                child: SizedBox(width: panelW, height: panelH, child: NotificationList(onClose: _closePanel)),
                              ),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
            ]);
          },
        ),
      ]),
    );
  }

  void _openPanelOrApp(LiveNotification n) {
    NotificationHub.i.open(n);
  }

  List<Widget> _satellites(Offset c, double ringR, double s, double glow) {
    if (glow < .05) return const <Widget>[];
    final list = <IslandActivity>[];
    if (ctl.primary != null) list.add(ctl.primary!);
    if (ctl.secondary != null) list.add(ctl.secondary!);
    final out = <Widget>[];
    for (var i = 0; i < list.length; i++) {
      final a = list[i];
      final ang = _phase.value * 2 * math.pi + i * math.pi + .6;
      final rr = ringR + (9 + (i == 0 ? 0 : 1)) * s;
      final size = (i == 0 ? 17.0 : 14.0) * s;
      final pos = Offset(c.dx + math.cos(ang) * rr, c.dy + math.sin(ang) * rr);
      out.add(Positioned(
        left: pos.dx - size / 2,
        top: pos.dy - size / 2,
        width: size,
        height: size,
        child: IgnorePointer(
          child: Opacity(
            opacity: glow,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: <BoxShadow>[BoxShadow(color: a.accent.withAlpha(150), blurRadius: 8, spreadRadius: 1)],
              ),
              child: ActivityBadge(activity: a, size: size, circle: true),
            ),
          ),
        ),
      ));
    }
    return out;
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

class _CoronaPainter extends CustomPainter {
  _CoronaPainter({
    required this.center,
    required this.ringR,
    required this.cutoutR,
    required this.phase,
    required this.glow,
    required this.accent,
    required this.drop,
    required this.ink,
    required this.thick,
  });

  final Offset center;
  final double ringR;
  final double cutoutR;
  final double phase;
  final double glow;
  final Color accent;
  final Rect? drop;
  final double ink;
  final double thick;

  @override
  void paint(Canvas canvas, Size size) {
    if (glow > .01) {
      final spin = phase * 2 * math.pi;
      final rect = Rect.fromCircle(center: center, radius: ringR);
      // corona glow
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thick * 3.2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: math.pi * 2,
            transform: GradientRotation(spin),
            colors: <Color>[
              accent.withAlpha((0 * 255).round()),
              accent.withAlpha((glow * 170).round()),
              Colors.white.withAlpha((glow * 200).round()),
              accent.withAlpha(0),
            ],
            stops: const <double>[0, .55, .62, 1],
          ).createShader(rect),
      );
      // faint base ring
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thick * .55
          ..color = Colors.white.withAlpha((glow * 46).round()),
      );
      // bright sweeping arc with a spark at its head
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thick
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            transform: GradientRotation(spin),
            colors: <Color>[
              accent.withAlpha(0),
              accent.withAlpha((glow * 230).round()),
              Colors.white.withAlpha((glow * 255).round()),
              accent.withAlpha(0),
            ],
            stops: const <double>[0, .5, .6, .61],
          ).createShader(rect),
      );
      final headAng = spin + math.pi * 2 * .6;
      final head = Offset(center.dx + math.cos(headAng) * ringR, center.dy + math.sin(headAng) * ringR);
      canvas.drawCircle(head, thick * .9, Paint()..color = Colors.white.withAlpha((glow * 255).round()));
      canvas.drawCircle(
        head,
        thick * 2.2,
        Paint()
          ..color = accent.withAlpha((glow * 140).round())
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    // droplet ink + liquid neck back to the ring
    final dr = drop;
    if (dr != null && ink > .01) {
      final inkColor = Color.lerp(Colors.black, accent, .22)!.withAlpha((ink * 255).round());
      final fill = Paint()..color = inkColor;
      final r2 = math.min(dr.width, dr.height) / 2;
      canvas.drawCircle(dr.center, r2, fill);
      final neck = metaballPath(center, ringR, dr.center, r2, handle: 2.6, reach: 3.2);
      if (neck != null) canvas.drawPath(neck, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _CoronaPainter o) => true;
}
