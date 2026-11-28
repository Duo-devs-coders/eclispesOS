import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'island_motion.dart';
import '../core/haptics.dart';
import '../core/prefs.dart';
import '../core/spring.dart';
import '../glass/liquid_glass.dart';
import 'activity_views.dart';
import 'island_controller.dart';
import 'notification_hub.dart';
import 'notification_list.dart';

/// "Peel Bar": a small glass pin tucked into the top edge. A new notification peels it
/// open into a banner (a second notification peeks out behind it); tapping the pin or the
/// banner unrolls your whole notification list.
class PeelIslandView extends StatefulWidget {
  const PeelIslandView({super.key});

  @override
  State<PeelIslandView> createState() => _PeelIslandViewState();
}

class _PeelIslandViewState extends State<PeelIslandView> with TickerProviderStateMixin {
  final IslandController ctl = IslandController.i;
  late final SpringValue _peel = SpringValue(this, 0);
  late final SpringValue _open = SpringValue(this, 0);
  bool _panel = false;
  IslandActivity? _shown;
  IslandActivity? _shownSecond;

  @override
  void initState() {
    super.initState();
    ctl.addListener(_onChange);
    NotificationHub.i.addListener(_onHub);
    Prefs.i.addListener(_onHub);
    _sync();
  }

  @override
  void dispose() {
    ctl.removeListener(_onChange);
    NotificationHub.i.removeListener(_onHub);
    Prefs.i.removeListener(_onHub);
    _peel.dispose();
    _open.dispose();
    super.dispose();
  }

  void _onHub() {
    if (mounted) setState(() {});
  }

  void _onChange() {
    if (!mounted) return;
    _sync();
    setState(() {});
  }

  void _sync() {
    final prim = ctl.primary;
    if (prim != null) _shown = prim;
    if (ctl.secondary != null) _shownSecond = ctl.secondary;
    final banner = ctl.alerting && !_panel;
    _peel.to(banner ? 1 : 0, stiffness: IslandMotion.k(190), damping: IslandMotion.d(20, 190));
    _open.to(_panel ? 1 : 0, stiffness: IslandMotion.k(260), damping: IslandMotion.d(24, 260));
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
    final top = 4.0 + p.islandOffsetY;

    final pinW = 50.0 * s;
    final pinH = 24.0 * s;
    final bannerW = math.min(size.width - 24, 360.0);
    const bannerH = 74.0;
    final panelW = size.width - 20;
    final panelH = math.min(size.height * .62, 540.0);

    double xFor(double w) {
      switch (p.peelSide) {
        case PeelSide.left:
          return 12;
        case PeelSide.right:
          return size.width - 12 - w;
        case PeelSide.center:
          return (size.width - w) / 2;
      }
    }

    final pinRect = Rect.fromLTWH(p.peelSide == PeelSide.center ? (size.width - pinW) / 2 : (p.peelSide == PeelSide.left ? 18 : size.width - 18 - pinW), top, pinW, pinH);
    final bannerRect = Rect.fromLTWH(xFor(bannerW), top, bannerW, bannerH);
    final panelRect = Rect.fromLTWH(10, top, panelW, panelH);

    final listen = Listenable.merge(<Listenable>[_peel.listenable, _open.listenable]);
    return Material(
      type: MaterialType.transparency,
      child: Stack(fit: StackFit.expand, children: <Widget>[
        if (_panel)
          Positioned.fill(
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _closePanel, child: const SizedBox.expand()),
          ),
        AnimatedBuilder(
          animation: listen,
          builder: (context, _) {
            final pe = _peel.value;
            final op = _open.value.clamp(0.0, 1.0).toDouble();
            final rect1 = Rect.lerp(pinRect, bannerRect, pe)!;
            final rect = Rect.lerp(rect1, panelRect, op)!;
            final radius = _lerp(_lerp(pinH / 2, 30, pe.clamp(0.0, 1.0).toDouble()), 34, op);
            final showBanner = pe > .02 && op < .98;
            final angle = (1 - pe.clamp(0.0, 1.0).toDouble()) * -.85 * (1 - op);

            return Stack(fit: StackFit.expand, children: <Widget>[
              // card peeking behind the banner for the second notification
              if (showBanner && _shownSecond != null && ctl.secondary != null)
                Positioned(
                  left: rect.left + 10,
                  top: rect.top + 10 * pe.clamp(0.0, 1.0).toDouble(),
                  width: rect.width - 20,
                  height: rect.height,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: (pe * .9).clamp(0.0, 1.0).toDouble(),
                      child: LiquidGlass(
                        radius: 28,
                        level: GlassLevel.card,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 5),
                            child: Text(_shownSecond!.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600, decoration: TextDecoration.none)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: rect.left,
                top: rect.top,
                width: rect.width,
                height: rect.height,
                child: Transform(
                  alignment: Alignment.topCenter,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0011)
                    ..rotateX(angle),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: op < .5 ? _openPanel : null,
                    onVerticalDragEnd: (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (_panel && v < -200) _closePanel();
                      if (!_panel && v < -150) ctl.collapseAlert();
                      if (!_panel && v > 150) _openPanel();
                    },
                    child: LiquidGlass(
                      radius: radius,
                      level: op > .1 ? GlassLevel.sheet : GlassLevel.hero,
                      interactive: op < .1,
                      shadow: true,
                      child: Stack(fit: StackFit.expand, children: <Widget>[
                        // curl highlight sweeping across while peeling
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(painter: _CurlPainter(pe.clamp(0.0, 1.0).toDouble() * (1 - op), p.peelSide)),
                          ),
                        ),
                        if (op < .6) _pinAndBanner(rect, pe, op, pinRect, bannerW),
                        if (op > .05)
                          Opacity(
                            opacity: ((op - .2) / .8).clamp(0.0, 1.0).toDouble(),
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
              ),
            ]);
          },
        ),
      ]),
    );
  }

  Widget _pinAndBanner(Rect rect, double pe, double op, Rect pinRect, double bannerW) {
    final count = NotificationHub.i.items.where((n) => !n.ongoing).length;
    final act = _shown;
    final pinOpacity = (1 - pe * 1.6).clamp(0.0, 1.0).toDouble() * (1 - op * 2).clamp(0.0, 1.0).toDouble();
    final bannerOpacity = ((pe - .35) / .65).clamp(0.0, 1.0).toDouble() * (1 - op * 2).clamp(0.0, 1.0).toDouble();
    return Stack(fit: StackFit.expand, children: <Widget>[
      Opacity(
        opacity: pinOpacity,
        child: Center(
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: <Widget>[
            const Icon(Icons.notifications_rounded, size: 14, color: Colors.white),
            if (count > 0) ...<Widget>[
              const SizedBox(width: 4),
              Text('$count', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, decoration: TextDecoration.none)),
            ],
          ]),
        ),
      ),
      if (act != null && bannerOpacity > .01)
        Opacity(
          opacity: bannerOpacity,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.center,
              minWidth: 0,
              maxWidth: bannerW,
              minHeight: 0,
              maxHeight: 74,
              child: SizedBox(width: bannerW, height: 74, child: ActivityAlert(activity: act)),
            ),
          ),
        ),
    ]);
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// A diagonal highlight band that slides over the glass as it peels open.
class _CurlPainter extends CustomPainter {
  const _CurlPainter(this.t, this.side);
  final double t;
  final PeelSide side;

  @override
  bool? hitTest(Offset position) => false;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= .01 || t >= .995) return;
    final from = side == PeelSide.left ? 0.0 : 1.0;
    final x = size.width * (from + (side == PeelSide.left ? 1 : -1) * t * 1.2);
    final band = size.width * .45;
    final rect = Rect.fromLTWH(x - band / 2, 0, band, size.height);
    final alpha = (math.sin(t * math.pi) * .34).clamp(0.0, 1.0).toDouble();
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: <Color>[Colors.white.withAlpha(0), Colors.white.withAlpha((alpha * 255).round()), Colors.white.withAlpha(0)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _CurlPainter o) => o.t != t || o.side != side;
}
