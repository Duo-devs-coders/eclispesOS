import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import 'lock_passcode.dart';
import '../glass/liquid_glass.dart';
import '../islands/notification_hub.dart';
import '../launcher/models/home_item.dart';
import '../launcher/ui/app_icon.dart';
import '../launcher/ui/builtin_widgets.dart';
import '../launcher/ui/wallpaper.dart';

const List<String> kLockWidgetKinds = <String>['battery', 'date', 'clock', 'countdown', 'yearprogress', 'todo', 'pomodoro', 'toggles', 'media'];
const List<String> _days = <String>['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const List<String> _months = <String>['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
String _2(int n) => n.toString().padLeft(2, '0');

String unlockAnimLabel(UnlockAnim a) => switch (a) {
      UnlockAnim.ripple => 'Liquid ripple',
      UnlockAnim.iris => 'Iris',
      UnlockAnim.curtain => 'Curtain',
      UnlockAnim.slideUp => 'Slide up',
      UnlockAnim.zoom => 'Zoom through',
      UnlockAnim.dissolve => 'Dissolve',
      UnlockAnim.eclipse => 'Eclipse',
    };

/// Mock lock screen: glass clock, notification stack, widgets, fingerprint, 7 unlock animations.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked, this.onApp, this.apps = const <LauncherApp>[], this.preview = false});
  final VoidCallback onUnlocked;
  final void Function(LauncherApp app)? onApp;
  final List<LauncherApp> apps;
  final bool preview;

  @override
  State<LockScreen> createState() => LockScreenState();
}

class LockScreenState extends State<LockScreen> with TickerProviderStateMixin {
  late final AnimationController _unlock = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _shine = AnimationController(vsync: this, duration: const Duration(seconds: 7));
  UnlockAnim _anim = UnlockAnim.ripple;
  bool _busy = false;
  bool _torch = false;
  Offset _origin = const Offset(.5, .82);
  double _drag = 0;
  bool _hasPass = false;
  bool _keypad = false;

  @override
  void initState() {
    super.initState();
    if (Prefs.i.glassTier != GlassTier.light) _shine.repeat();
    LockPasscode.i.has().then((v) {
      if (mounted) setState(() => _hasPass = v);
    });
    _unlock.addStatusListener((s) {
      if (s == AnimationStatus.completed && !widget.preview) widget.onUnlocked();
    });
  }

  @override
  void dispose() {
    _unlock.dispose();
    _scan.dispose();
    _shine.dispose();
    super.dispose();
  }

  /// Plays an unlock animation (used by the settings preview too).
  Future<void> play(UnlockAnim a) async {
    if (_busy) return;
    _busy = true;
    _anim = a;
    Haptic.medium();
    _unlock.duration = Duration(milliseconds: (950 * Prefs.i.motionScale.clamp(.3, 1.2).toDouble()).round());
    await _unlock.forward(from: 0);
    if (widget.preview) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (mounted) _unlock.value = 0;
    }
    _busy = false;
  }

  Future<void> _fingerprint() async {
    if (_busy) return;
    Haptic.tap();
    await _scan.forward(from: 0);
    if (!mounted) return;
    _scan.value = 0;
    play(Prefs.i.lockAnim);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) {
        final p = Prefs.i;
        final content = _content(size, pad, p);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: !p.lockSwipe || widget.preview ? null : (d) => _drag = (_drag - d.delta.dy).clamp(0.0, 400.0).toDouble(),
          onVerticalDragEnd: !p.lockSwipe || widget.preview
              ? null
              : (d) {
                  if (_drag > 110 || (d.primaryVelocity ?? 0) < -900) {
                    _origin = const Offset(.5, .9);
                    if (_hasPass) {
                      setState(() => _keypad = true);
                    } else {
                      play(p.lockAnim);
                    }
                  }
                  _drag = 0;
                },
          child: AnimatedBuilder(animation: _unlock, builder: (context, _) => _wrap(content, size)),
        );
      },
    );
  }

  // ── unlock animation wrapper ──
  Widget _wrap(Widget child, Size size) {
    final t = _unlock.value;
    if (t == 0) return child;
    final e = Curves.easeInOutCubic.transform(t);
    final o = Offset(size.width * _origin.dx, size.height * _origin.dy);
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    switch (_anim) {
      case UnlockAnim.ripple:
      case UnlockAnim.iris:
        final r = maxR * Curves.easeOutCubic.transform(t);
        return Stack(fit: StackFit.expand, children: <Widget>[
          ClipPath(clipper: _HoleClipper(o, r), child: child),
          if (_anim == UnlockAnim.ripple) IgnorePointer(child: CustomPaint(painter: _RipplePainter(o, maxR, t))),
          if (_anim == UnlockAnim.iris) IgnorePointer(child: CustomPaint(painter: _RingPainter(o, r, 1 - t))),
        ]);
      case UnlockAnim.curtain:
        final dx = size.width / 2 * e;
        return Stack(fit: StackFit.expand, children: <Widget>[
          Transform.translate(offset: Offset(-dx, 0), child: ClipRect(clipper: _HalfClipper(true), child: child)),
          Transform.translate(offset: Offset(dx, 0), child: ClipRect(clipper: _HalfClipper(false), child: child)),
        ]);
      case UnlockAnim.slideUp:
        return Opacity(opacity: (1 - math.max(0.0, (t - .6) / .4)).clamp(0.0, 1.0).toDouble(), child: Transform.translate(offset: Offset(0, -size.height * Curves.easeInCubic.transform(t)), child: child));
      case UnlockAnim.zoom:
        return Opacity(
          opacity: (1 - e).clamp(0.0, 1.0).toDouble(),
          child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 18 * e + .01, sigmaY: 18 * e + .01), child: Transform.scale(scale: 1 + 1.1 * e, child: child)),
        );
      case UnlockAnim.dissolve:
        return Opacity(opacity: (1 - e).clamp(0.0, 1.0).toDouble(), child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 34 * e + .01, sigmaY: 34 * e + .01), child: child));
      case UnlockAnim.eclipse:
        final grow = Curves.easeIn.transform((t / .5).clamp(0.0, 1.0).toDouble());
        final fade = ((t - .5) / .5).clamp(0.0, 1.0).toDouble();
        return Stack(fit: StackFit.expand, children: <Widget>[
          if (t < .5) child,
          IgnorePointer(child: CustomPaint(painter: _EclipsePainter(o, maxR * grow, fade, t))),
        ]);
    }
  }

  // ── lock content ──
  Widget _content(Size size, EdgeInsets pad, Prefs p) {
    final cardTop = size.height * .6;
    return Stack(fit: StackFit.expand, children: <Widget>[
      const WallpaperLayer(),
      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Colors.black.withAlpha(30), Colors.transparent, Colors.black.withAlpha(110)]))))
      ,
      _TimeBlock(shine: _shine, size: size, pad: pad),
      if (p.lockWidgets.isNotEmpty)
        Positioned(left: 20, right: 20, top: size.height * (p.lockClock == LockClockStyle.glass ? .56 : .46) - (p.lockNotifs ? 36 : 0), height: 86, child: _widgetRow(p)),
      if (p.lockNotifs) Positioned(left: 14, right: 14, top: cardTop + (p.lockWidgets.isNotEmpty ? 56 : 0), child: _NotifStack(apps: widget.apps)),
      if (p.lockFingerprint || (!p.lockSwipe && !_hasPass))
        Positioned(
          left: 0,
          right: 0,
          bottom: pad.bottom + (p.lockShortcuts ? 150 : 60) + (_hasPass && !widget.preview ? 28 : 0),
          child: Center(
            child: GestureDetector(
              onTap: _fingerprint,
              child: AnimatedBuilder(
                animation: _scan,
                builder: (context, _) {
                  final v = _scan.value;
                  return SizedBox(
                    width: 96,
                    height: 96,
                    child: Stack(alignment: Alignment.center, children: <Widget>[
                      if (v > 0) CustomPaint(size: const Size(96, 96), painter: _ScanPainter(v)),
                      Icon(Icons.fingerprint_rounded, size: 70, color: Color.lerp(Colors.white, const Color(0xFF7CFFB2), v)),
                    ]),
                  );
                },
              ),
            ),
          ),
        ),
      if (_hasPass && !widget.preview)
        Positioned(
          left: 0,
          right: 0,
          bottom: pad.bottom + (p.lockShortcuts ? 126 : 36),
          child: Center(
            child: GestureDetector(
              onTap: () => setState(() => _keypad = true),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(18)), child: const Text('Enter passcode', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, decoration: TextDecoration.none))),
            ),
          ),
        ),
      if (p.lockShortcuts) Positioned(left: 22, right: 22, bottom: pad.bottom + 34, child: _shortcuts()),
      if (_keypad && !widget.preview)
        Positioned.fill(
          child: _PasscodePad(
            onCancel: () => setState(() => _keypad = false),
            onSuccess: () {
              setState(() => _keypad = false);
              _origin = const Offset(.5, .6);
              play(Prefs.i.lockAnim);
            },
          ),
        ),
      Positioned(bottom: pad.bottom + 10, left: size.width * .3, right: size.width * .3, child: Container(height: 5, decoration: BoxDecoration(color: Colors.white.withAlpha(150), borderRadius: BorderRadius.circular(3)))),
    ]);
  }

  Widget _widgetRow(Prefs p) {
    final kinds = p.lockWidgets.where(kLockWidgetKinds.contains).take(3).toList();
    final cfgAll = p.lockWidgetCfg;
    return Row(children: <Widget>[
      for (var i = 0; i < kinds.length; i++) ...<Widget>[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: BuiltinWidget(
            item: HomeItem(id: 'lock_${kinds[i]}', type: HomeItemType.builtin, page: 0, x: 0, y: 0, width: kinds.length == 1 ? 3 : 2, height: 1, kind: kinds[i], config: cfgAll[kinds[i]] is Map ? Map<String, dynamic>.from(cfgAll[kinds[i]] as Map) : null),
            onConfig: (c) => p.setLockWidgetCfg(kinds[i], c),
            onSearch: () {},
            preview: true,
          ),
        ),
      ],
    ]);
  }

  Widget _shortcuts() {
    LauncherApp? camera;
    for (final a in widget.apps) {
      if (a.packageName.toLowerCase().contains('camera') || a.name.toLowerCase().contains('camera')) {
        camera = a;
        break;
      }
    }
    return ListenableBuilder(
      listenable: NotificationHub.i,
      builder: (context, _) {
        final m = NotificationHub.i.media;
        return Row(children: <Widget>[
          GestureDetector(
            onTap: () async {
              Haptic.tap();
              final on = await Native.setTorch(!_torch);
              if (mounted) setState(() => _torch = on);
            },
            child: LiquidGlass(radius: 33, level: GlassLevel.card, interactive: true, tint: _torch ? const Color(0x55FFFFFF) : null, child: SizedBox(width: 66, height: 66, child: Icon(Icons.flashlight_on_rounded, color: _torch ? Colors.white : Colors.white, size: 28))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LiquidGlass(
              radius: 33,
              level: GlassLevel.card,
              child: SizedBox(
                height: 66,
                child: Row(children: <Widget>[
                  const SizedBox(width: 10),
                  Container(width: 44, height: 44, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: <Color>[Color(0xFF5B4BFF), Color(0xFF9B5BFF)])), child: const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 22)),
                  const SizedBox(width: 10),
                  Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(m?.title.isNotEmpty == true ? m!.title : 'No Media', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700, decoration: TextDecoration.none)), Text(m?.artist.isNotEmpty == true ? m!.artist : 'Smart Action', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13, decoration: TextDecoration.none))])),
                  GestureDetector(onTap: () => Native.playPause(), child: Container(width: 44, height: 44, margin: const EdgeInsets.only(right: 11), decoration: BoxDecoration(color: Colors.white.withAlpha(60), shape: BoxShape.circle), child: Icon(m?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white))),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: camera == null || widget.onApp == null ? null : () => widget.onApp!(camera!),
            child: const LiquidGlass(radius: 33, level: GlassLevel.card, interactive: true, child: SizedBox(width: 66, height: 66, child: Icon(Icons.photo_camera_outlined, color: Colors.white, size: 28))),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────── time block ─────────────────────────
class _TimeBlock extends StatefulWidget {
  const _TimeBlock({required this.shine, required this.size, required this.pad});
  final Animation<double> shine;
  final Size size;
  final EdgeInsets pad;
  @override
  State<_TimeBlock> createState() => _TimeBlockState();
}

class _TimeBlockState extends State<_TimeBlock> {
  late DateTime _now = DateTime.now();
  late final Stream<DateTime> _s = Stream<DateTime>.periodic(const Duration(seconds: 1), (_) => DateTime.now());

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DateTime>(
      stream: _s,
      initialData: _now,
      builder: (context, snap) {
        final now = snap.data ?? _now;
        final p = Prefs.i;
        final size = widget.size;
        final color = Color(p.lockClockColor);
        final hhmm = '${_2(now.hour)}${_2(now.minute)}';
        final date = '${_days[now.weekday - 1]}, ${_months[now.month - 1]} ${now.day}';
        Widget clock;
        double top = widget.pad.top + 64;
        switch (p.lockClock) {
          case LockClockStyle.glass:
            final dh = size.height * .4 * p.lockClockSize;
            final dw = math.min((size.width - 56) / 4.6, dh / 3.4);
            clock = _GlassDigits(text: hhmm, dw: dw, dh: dh, color: color, glass: p.lockGlass, shine: widget.shine);
            top = widget.pad.top + 110;
            break;
          case LockClockStyle.wide:
            clock = _gradientText('${_2(now.hour)}:${_2(now.minute)}', 104 * p.lockClockSize, FontWeight.w700, color);
            top = widget.pad.top + 120;
            break;
          case LockClockStyle.minimal:
            clock = Text('${_2(now.hour)}:${_2(now.minute)}', style: TextStyle(color: Colors.white, fontSize: 96 * p.lockClockSize, fontWeight: FontWeight.w200, decoration: TextDecoration.none, height: 1));
            top = widget.pad.top + 130;
            break;
          case LockClockStyle.bold:
            clock = Column(children: <Widget>[_gradientText(_2(now.hour), 130 * p.lockClockSize, FontWeight.w900, color), Transform.translate(offset: Offset(0, -26 * p.lockClockSize), child: _gradientText(_2(now.minute), 130 * p.lockClockSize, FontWeight.w900, Colors.white))]);
            top = widget.pad.top + 90;
            break;
          case LockClockStyle.analog:
            final s = math.min(size.width * .62, 260.0) * p.lockClockSize;
            clock = SizedBox(width: s, height: s, child: CustomPaint(painter: _AnalogLock(now, color)));
            top = widget.pad.top + 130;
            break;
        }
        return Stack(fit: StackFit.expand, children: <Widget>[
          if (p.lockShowDate) Positioned(top: widget.pad.top + 62, left: 0, right: 0, child: Center(child: Text(date, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700, decoration: TextDecoration.none, shadows: <Shadow>[Shadow(blurRadius: 10, color: Color(0x66000000))])))),
          Positioned(top: top, left: 0, right: 0, child: Center(child: clock)),
        ]);
      },
    );
  }

  Widget _gradientText(String t, double fs, FontWeight w, Color c) => ShaderMask(
        shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Colors.white, c]).createShader(r),
        child: Text(t, style: TextStyle(color: Colors.white, fontSize: fs, fontWeight: w, height: 1, decoration: TextDecoration.none, shadows: const <Shadow>[Shadow(blurRadius: 24, color: Color(0x55000000))])),
      );
}

// ───────────────────────── glass digits ─────────────────────────
Path _digitPath(int d, double dw, double dh) {
  final t = dw * .30;
  final segs = <String, RRect>{
    'a': RRect.fromLTRBR(t * .25, 0, dw - t * .25, t, Radius.circular(t / 2)),
    'g': RRect.fromLTRBR(t * .25, dh / 2 - t / 2, dw - t * .25, dh / 2 + t / 2, Radius.circular(t / 2)),
    'd': RRect.fromLTRBR(t * .25, dh - t, dw - t * .25, dh, Radius.circular(t / 2)),
    'f': RRect.fromLTRBR(0, t * .3, t, dh / 2 + t * .2, Radius.circular(t / 2)),
    'b': RRect.fromLTRBR(dw - t, t * .3, dw, dh / 2 + t * .2, Radius.circular(t / 2)),
    'e': RRect.fromLTRBR(0, dh / 2 - t * .2, t, dh - t * .3, Radius.circular(t / 2)),
    'c': RRect.fromLTRBR(dw - t, dh / 2 - t * .2, dw, dh - t * .3, Radius.circular(t / 2)),
  };
  const map = <int, String>{0: 'abcdef', 1: 'bc', 2: 'abged', 3: 'abgcd', 4: 'fgbc', 5: 'afgcd', 6: 'afgedc', 7: 'abc', 8: 'abcdefg', 9: 'abcdfg'};
  Path out = Path();
  for (final ch in map[d]!.split('')) {
    out = Path.combine(PathOperation.union, out, Path()..addRRect(segs[ch]!));
  }
  return out;
}

class _GlassDigits extends StatelessWidget {
  const _GlassDigits({required this.text, required this.dw, required this.dh, required this.color, required this.glass, required this.shine});
  final String text;
  final double dw;
  final double dh;
  final Color color;
  final bool glass;
  final Animation<double> shine;

  @override
  Widget build(BuildContext context) {
    final tier = Prefs.i.effectiveTier;
    final gap = dw * .28;
    final widgets = <Widget>[];
    for (var i = 0; i < text.length; i++) {
      final path = _digitPath(int.parse(text[i]), dw, dh);
      widgets.add(SizedBox(
        width: dw,
        height: dh,
        child: Stack(children: <Widget>[
          if (glass)
            Positioned.fill(
              child: ClipPath(
                clipper: _PathClipper(path),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: tier == GlassTier.light ? 7 : 3.2, sigmaY: tier == GlassTier.light ? 7 : 3.2, tileMode: TileMode.clamp),
                  child: Container(color: color.withAlpha(tier == GlassTier.light ? 90 : 70)),
                ),
              ),
            ),
          Positioned.fill(child: AnimatedBuilder(animation: shine, builder: (context, _) => CustomPaint(painter: _GlassPathPainter(path, color, glass, tier, shine.value, i)))),
        ]),
      ));
      if (i == 1) widgets.add(SizedBox(width: gap, height: dh, child: _Colon(color: color, h: dh)));
      if (i != text.length - 1) widgets.add(SizedBox(width: gap * .55));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: widgets);
  }
}

class _Colon extends StatelessWidget {
  const _Colon({required this.color, required this.h});
  final Color color;
  final double h;
  @override
  Widget build(BuildContext context) => Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
        for (var i = 0; i < 2; i++) Container(width: 14, height: 14, margin: EdgeInsets.symmetric(vertical: h * .09), decoration: BoxDecoration(shape: BoxShape.circle, color: color.withAlpha(170), border: Border.all(color: Colors.white70, width: 1.4))),
      ]);
}

class _PathClipper extends CustomClipper<Path> {
  _PathClipper(this.path);
  final Path path;
  @override
  Path getClip(Size size) => path;
  @override
  bool shouldReclip(covariant _PathClipper old) => old.path != path;
}

class _GlassPathPainter extends CustomPainter {
  _GlassPathPainter(this.path, this.color, this.glass, this.tier, this.shine, this.index);
  final Path path;
  final Color color;
  final bool glass;
  final GlassTier tier;
  final double shine;
  final int index;

  @override
  void paint(Canvas canvas, Size s) {
    final b = path.getBounds();
    if (!glass) {
      canvas.drawPath(path, Paint()..color = color.withAlpha(235));
      return;
    }
    // body tint gradient
    canvas.drawPath(path, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[color.withAlpha(95), color.withAlpha(25), color.withAlpha(70)]).createShader(b));
    if (tier == GlassTier.ultra) {
      canvas.save();
      canvas.translate(-1.6, 0);
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x66FF4D6A)..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6));
      canvas.restore();
      canvas.save();
      canvas.translate(1.6, 0);
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x6648B6FF)..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6));
      canvas.restore();
    }
    // lit rim (top-left bright, bottom-right soft)
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Colors.white.withAlpha(240), Colors.white.withAlpha(30), Colors.white.withAlpha(150)], stops: const <double>[0, .55, 1]).createShader(b));
    // inner glow
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = Colors.white.withAlpha(46)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    if (tier != GlassTier.light) {
      // travelling specular streak
      final x = (shine * 2.4 - .7) * b.width * 1.6 + index * -6;
      final streak = Rect.fromLTWH(x - 26, b.top, 52, b.height);
      canvas.drawRect(streak, Paint()..shader = LinearGradient(colors: <Color>[Colors.transparent, Colors.white.withAlpha(95), Colors.transparent]).createShader(streak));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassPathPainter old) => old.shine != shine || old.path != path || old.color != color || old.glass != glass || old.tier != tier;
}

class _AnalogLock extends CustomPainter {
  _AnalogLock(this.now, this.color);
  final DateTime now;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = Colors.white.withAlpha(26));
    canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white.withAlpha(120));
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final o = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(c + o * (r * .86), c + o * (r * .95), Paint()..color = Colors.white..strokeWidth = i % 3 == 0 ? 4 : 2..strokeCap = StrokeCap.round);
    }
    void hand(double a, double len, double w, Color col) => canvas.drawLine(c, c + Offset(math.sin(a), -math.cos(a)) * (r * len), Paint()..color = col..strokeWidth = w..strokeCap = StrokeCap.round);
    hand((now.hour % 12 + now.minute / 60) * math.pi / 6, .5, 8, Colors.white);
    hand((now.minute + now.second / 60) * math.pi / 30, .78, 5, Colors.white);
    hand(now.second * math.pi / 30, .85, 2.4, color);
    canvas.drawCircle(c, 6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _AnalogLock old) => old.now != now || old.color != color;
}

// ───────────────────────── notification stack ─────────────────────────
class _NotifStack extends StatelessWidget {
  const _NotifStack({required this.apps});
  final List<LauncherApp> apps;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationHub.i,
      builder: (context, _) {
        final items = NotificationHub.i.items.where((n) => !n.ongoing).toList().reversed.take(3).toList();
        if (items.isEmpty) return const SizedBox.shrink();
        final n = items.first;
        final app = NotificationHub.i.appFor(n.packageName);
        return SizedBox(
          height: 112,
          child: Stack(clipBehavior: Clip.none, children: <Widget>[
            for (var k = math.min(items.length, 3) - 1; k >= 1; k--)
              Positioned(left: 14.0 * k, right: 14.0 * k, top: 8.0 * k, height: 90, child: Opacity(opacity: .75 - k * .2, child: const LiquidGlass(radius: 30, level: GlassLevel.sheet, child: SizedBox.expand()))),
            Positioned.fill(
              bottom: 12,
              child: LiquidGlass(
                radius: 30,
                level: GlassLevel.card,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: <Widget>[
                    AppIcon(app: app, size: 50),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                        Row(children: <Widget>[Expanded(child: Text(n.title.isEmpty ? n.appName : n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800, decoration: TextDecoration.none))), if (items.length > 1) Text('+${items.length - 1}', style: const TextStyle(color: Colors.white70, fontSize: 13, decoration: TextDecoration.none))]),
                        const SizedBox(height: 3),
                        Text(Prefs.i.islandHideContent ? 'Notification' : n.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.25, decoration: TextDecoration.none)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

// ───────────────────────── painters / clippers ─────────────────────────
class _HoleClipper extends CustomClipper<Path> {
  _HoleClipper(this.c, this.r);
  final Offset c;
  final double r;
  @override
  Path getClip(Size size) => Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addOval(Rect.fromCircle(center: c, radius: math.max(0.0, r))));
  @override
  bool shouldReclip(covariant _HoleClipper old) => old.r != r || old.c != c;
}

class _HalfClipper extends CustomClipper<Rect> {
  _HalfClipper(this.left);
  final bool left;
  @override
  Rect getClip(Size s) => left ? Rect.fromLTWH(0, 0, s.width / 2, s.height) : Rect.fromLTWH(s.width / 2, 0, s.width / 2, s.height);
  @override
  bool shouldReclip(covariant _HalfClipper old) => false;
}

class _RipplePainter extends CustomPainter {
  _RipplePainter(this.o, this.maxR, this.t);
  final Offset o;
  final double maxR;
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    for (var i = 0; i < 3; i++) {
      final tt = (t * 1.25 - i * .12).clamp(0.0, 1.0).toDouble();
      if (tt <= 0) continue;
      final r = maxR * Curves.easeOutCubic.transform(tt);
      canvas.drawCircle(o, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 5 - i * 1.2..color = Colors.white.withAlpha(((1 - tt) * 170).round()));
      canvas.drawCircle(o, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 26..color = Colors.white.withAlpha(((1 - tt) * 26).round())..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    }
  }

  @override
  bool shouldRepaint(covariant _RipplePainter old) => old.t != t;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.o, this.r, this.a);
  final Offset o;
  final double r;
  final double a;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawCircle(o, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white.withAlpha((a.clamp(0.0, 1.0).toDouble() * 200).round()));
  @override
  bool shouldRepaint(covariant _RingPainter old) => old.r != r;
}

class _EclipsePainter extends CustomPainter {
  _EclipsePainter(this.o, this.r, this.fade, this.t);
  final Offset o;
  final double r;
  final double fade;
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final a = ((1 - fade) * 255).round();
    canvas.drawCircle(o, r, Paint()..color = Color.fromARGB(a, 4, 5, 10));
    // corona
    final glow = (math.sin(math.min(1.0, t * 2) * math.pi / 1) * 200).clamp(0, 255).round();
    canvas.drawCircle(o, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 18..color = Color.fromARGB((glow * (1 - fade)).round(), 255, 184, 107)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
  }

  @override
  bool shouldRepaint(covariant _EclipsePainter old) => old.t != t;
}

class _ScanPainter extends CustomPainter {
  _ScanPainter(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    canvas.drawCircle(c, 40 + 8 * v, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFF7CFFB2).withAlpha(((1 - v) * 200).round()));
    final y = s.height * (.2 + .6 * (v < .5 ? v * 2 : 2 - v * 2));
    canvas.drawLine(Offset(s.width * .2, y), Offset(s.width * .8, y), Paint()..color = const Color(0xFF7CFFB2).withAlpha(200)..strokeWidth = 2.5..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
  }

  @override
  bool shouldRepaint(covariant _ScanPainter old) => old.v != v;
}


// ───────────────────────── passcode pad ─────────────────────────
class _PasscodePad extends StatefulWidget {
  const _PasscodePad({required this.onSuccess, required this.onCancel});
  final VoidCallback onSuccess;
  final VoidCallback onCancel;
  @override
  State<_PasscodePad> createState() => _PasscodePadState();
}

class _PasscodePadState extends State<_PasscodePad> with SingleTickerProviderStateMixin {
  String _pin = '';
  String _msg = '';
  int _lock = 0;
  bool _checking = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    _tick();
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _tick() async {
    final l = await LockPasscode.i.lockedFor();
    if (!mounted) return;
    setState(() => _lock = l);
    if (l > 0) Future<void>.delayed(const Duration(seconds: 1), _tick);
  }

  Future<void> _submit() async {
    if (_checking || _pin.length < 4) return;
    _checking = true;
    final ok = await LockPasscode.i.verify(_pin);
    _checking = false;
    if (!mounted) return;
    if (ok) {
      widget.onSuccess();
      return;
    }
    Haptic.medium();
    _shake.forward(from: 0);
    await _tick();
    final left = await LockPasscode.i.triesLeft();
    if (!mounted) return;
    setState(() {
      _pin = '';
      _msg = _lock > 0 ? 'Too many attempts' : 'Wrong passcode. $left tries left';
    });
  }

  void _press(String d) {
    if (_lock > 0 || _pin.length >= 6) return;
    Haptic.tap();
    setState(() {
      _pin += d;
      _msg = '';
    });
    // auto-submit at 6 digits; 4 and 5 digit codes use the OK button
    if (_pin.length == 6) _submit();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            color: Colors.black.withAlpha(110),
            padding: EdgeInsets.only(top: pad.top + 60, bottom: pad.bottom + 18),
            child: DefaultTextStyle(
              style: const TextStyle(color: Colors.white, decoration: TextDecoration.none),
              child: Column(children: <Widget>[
                const Text('Enter passcode', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 22),
                AnimatedBuilder(
                  animation: _shake,
                  builder: (context, child) => Transform.translate(offset: Offset(math.sin(_shake.value * math.pi * 6) * 12 * (1 - _shake.value), 0), child: child),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                    for (var k = 0; k < 6; k++)
                      AnimatedContainer(duration: const Duration(milliseconds: 150), margin: const EdgeInsets.symmetric(horizontal: 7), width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: k < _pin.length ? Colors.white : Colors.white.withAlpha(30), border: Border.all(color: Colors.white54, width: .8))),
                  ]),
                ),
                const SizedBox(height: 14),
                SizedBox(height: 20, child: Text(_lock > 0 ? 'Locked. Try again in ${_lock}s' : _msg, style: TextStyle(color: _lock > 0 ? const Color(0xFFFF7A70) : Colors.white70, fontSize: 14))),
                const Spacer(),
                for (final row in const <List<String>>[<String>['1', '2', '3'], <String>['4', '5', '6'], <String>['7', '8', '9'], <String>['x', '0', 'ok']])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[for (final k in row) _key(k)]),
                  ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () {
                    if (_pin.isNotEmpty) {
                      setState(() => _pin = _pin.substring(0, _pin.length - 1));
                    } else {
                      widget.onCancel();
                    }
                  },
                  child: Padding(padding: const EdgeInsets.all(10), child: Text(_pin.isEmpty ? 'Cancel' : 'Delete', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _key(String k) {
    final special = k == 'x' || k == 'ok';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: GestureDetector(
        onTap: k == 'x' ? null : (k == 'ok' ? _submit : () => _press(k)),
        child: Container(
          width: 76,
          height: 76,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: k == 'x' ? Colors.transparent : Colors.white.withAlpha(special ? 60 : 34), border: k == 'x' ? null : Border.all(color: Colors.white24, width: .8)),
          child: k == 'x' ? const SizedBox.shrink() : (k == 'ok' ? const Icon(Icons.check_rounded, size: 30) : Text(k, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w400))),
        ),
      ),
    );
  }
}
