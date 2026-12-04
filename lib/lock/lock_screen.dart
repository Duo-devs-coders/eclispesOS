import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import 'lock_passcode.dart';
import 'passcode_ui.dart';
import 'scan_effects.dart';
import '../glass/liquid_glass.dart';
import '../islands/notification_hub.dart';
import '../launcher/models/home_item.dart';
import '../launcher/ui/app_icon.dart';
import '../launcher/ui/builtin_widgets.dart';
import '../launcher/ui/wallpaper.dart';
import '../settings/settings_ui.dart';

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
  const LockScreen({super.key, this.controller, this.onUnlockStart, required this.onUnlocked, this.onApp, this.apps = const <LauncherApp>[], this.preview = false, this.startEditing = false, this.onEditDone});
  final bool startEditing;
  final VoidCallback? onEditDone;
  final VoidCallback onUnlocked;
  final VoidCallback? onUnlockStart;
  final LockController? controller;
  final void Function(LauncherApp app)? onApp;
  final List<LauncherApp> apps;
  final bool preview;

  @override
  State<LockScreen> createState() => LockScreenState();
}

/// Drives a [LockScreen] from outside (settings preview) without a GlobalKey.
class LockController {
  LockScreenState? _s;
  void play(UnlockAnim a) => _s?.play(a);
  void scan([ScanEffect? e]) => _s?.scanWith(e);
}

class LockScreenState extends State<LockScreen> with TickerProviderStateMixin {
  late final AnimationController _unlock = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 1150));
  late final AnimationController _shine = AnimationController(vsync: this, duration: const Duration(seconds: 7));
  UnlockAnim _anim = UnlockAnim.ripple;
  bool _busy = false;
  late bool _edit = widget.startEditing;
  bool _torch = false;

  void _openEditor() {
    Haptic.medium();
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (ctx) => Scaffold(
        backgroundColor: Colors.black,
        body: LockScreen(preview: true, startEditing: true, apps: widget.apps, onUnlocked: () {}, onEditDone: () => Navigator.of(ctx).pop()),
      ),
    ));
  }

  void _endEdit() {
    setState(() => _edit = false);
    widget.onEditDone?.call();
  }

  void _resetPositions() {
    final p = Prefs.i;
    p.lockClockX = 0;
    p.lockClockY = -1;
    p.lockDateX = 0;
    p.lockDateY = -1;
    p.lockWidgetsAuto = true;
    p.lockNotifY = -1;
  }

  void _quickSettings() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final p = Prefs.i;
          return DefaultTextStyle(
            style: const TextStyle(color: Colors.white, decoration: TextDecoration.none),
            child: SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .72),
                child: ListView(padding: const EdgeInsets.fromLTRB(4, 12, 4, 12), children: <Widget>[
                  Center(child: Container(width: 38, height: 5, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3)))),
                  const Padding(padding: EdgeInsets.fromLTRB(18, 14, 18, 4), child: Text('Customise lock screen', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
                  const Padding(padding: EdgeInsets.fromLTRB(18, 0, 18, 6), child: Text('Drag the clock, date, widgets and notifications with your finger. The fingerprint and shortcuts stay put.', style: TextStyle(fontSize: 12.5, color: Colors.white60))),
                  SettingsSlider(title: 'Clock size', value: p.lockClockSize, min: .4, max: 1.4, display: '${(p.lockClockSize * 100).round()}%', onChanged: (v) => p.lockClockSize = v),
                  SettingsSlider(title: 'Date size', value: p.lockDateSize, min: 11, max: 34, display: '${p.lockDateSize.round()}', onChanged: (v) => p.lockDateSize = v),
                  SettingsSlider(title: 'Notification size', value: p.lockNotifScale, min: .5, max: 1.1, display: '${(p.lockNotifScale * 100).round()}%', onChanged: (v) => p.lockNotifScale = v),
                  SettingsChoice<String>(
                    title: 'Font',
                    value: p.lockFont,
                    options: const <String, String>{'sans-serif': 'Default', 'sans-serif-light': 'Light', 'sans-serif-condensed': 'Condensed', 'serif': 'Serif', 'monospace': 'Mono', 'casual': 'Casual', 'cursive': 'Script'},
                    onChanged: (v) => p.lockFont = v,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                    child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
                      const Text('Clock colour', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      for (final c in const <int>[0xFFFFFFFF, 0xFF5EC8FF, 0xFF7CFFB2, 0xFFFF7AA8, 0xFFFFB86B, 0xFFB38CFF, 0xFFFFE066])
                        GestureDetector(
                          onTap: () => p.lockClockColor = c,
                          child: Container(width: 32, height: 32, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: p.lockClockColor == c ? Colors.white : Colors.white24, width: p.lockClockColor == c ? 3 : 1))),
                        ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                    child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
                      const Text('Date colour', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      for (final c in const <int>[0xFFFFFFFF, 0xFF5EC8FF, 0xFF7CFFB2, 0xFFFF7AA8, 0xFFFFB86B, 0xFFB38CFF, 0xFFFFE066])
                        GestureDetector(
                          onTap: () => p.lockDateColor = c,
                          child: Container(width: 32, height: 32, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: p.lockDateColor == c ? Colors.white : Colors.white24, width: p.lockDateColor == c ? 3 : 1))),
                        ),
                    ]),
                  ),
                  SettingsSwitch(title: 'Liquid glass clock', value: p.lockGlass, onChanged: (v) => p.lockGlass = v),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                    child: Row(children: <Widget>[
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            Haptic.tap();
                            _resetPositions();
                          },
                          child: Container(padding: const EdgeInsets.symmetric(vertical: 13), alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white.withAlpha(24), borderRadius: BorderRadius.circular(16)), child: const Text('Reset positions', style: TextStyle(fontWeight: FontWeight.w700))),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _editBar(EdgeInsets pad) => Positioned(
        top: pad.top + 8,
        left: 14,
        right: 14,
        child: Row(children: <Widget>[
          GestureDetector(
            onTap: _endEdit,
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: const Text('Done', style: TextStyle(color: Colors.black, fontSize: 15, fontWeight: FontWeight.w800, decoration: TextDecoration.none))),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _quickSettings,
            child: Container(width: 42, height: 42, decoration: BoxDecoration(color: Colors.white.withAlpha(46), shape: BoxShape.circle, border: Border.all(color: Colors.white38)), child: const Icon(Icons.tune_rounded, color: Colors.white, size: 22)),
          ),
        ]),
      );
  Offset _origin = const Offset(.5, .82);
  double _drag = 0;
  bool _hasPass = false;
  bool _keypad = false;
  bool _notifPage = false;
  bool _scanning = false;
  bool _fired = false;
  ScanEffect _fx = ScanEffect.flames;
  Offset _fpOrigin = const Offset(.5, .8);

  @override
  void initState() {
    super.initState();
    widget.controller?._s = this;
    if (Prefs.i.glassTier == GlassTier.ultra) _shine.repeat();
    _scan.addListener(_onScan);
    LockPasscode.i.has().then((v) {
      if (mounted) setState(() => _hasPass = v);
    });
    _unlock.addStatusListener((s) {
      if (s == AnimationStatus.completed && !widget.preview) widget.onUnlocked();
    });
  }

  @override
  void dispose() {
    if (widget.controller?._s == this) widget.controller?._s = null;
    _scan.removeListener(_onScan);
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
    widget.onUnlockStart?.call();
    _unlock.duration = Duration(milliseconds: (950 * Prefs.i.motionScale.clamp(.3, 1.2).toDouble()).round());
    await _unlock.forward(from: 0);
    if (widget.preview) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (mounted) _unlock.value = 0;
    }
    _busy = false;
  }

  // The scan runs while the finger is held. Holding for the full time unlocks; letting go early fades it out.
  void _onScan() {
    if (_scanning && !_fired && _scan.value >= .999) {
      _fired = true;
      _origin = _fpOrigin;
      Haptic.medium();
      play(Prefs.i.lockAnim).whenComplete(() {
        if (!mounted) return;
        _scan.value = 0;
        _scanning = false;
      });
    }
  }

  void _holdStart() {
    if (_busy || _edit || _scanning && _fired) return;
    _scan.stop();
    _scanning = true;
    _fired = false;
    setState(() => _fx = Prefs.i.lockScan);
    Haptic.tap();
    final ms = Prefs.i.lockHoldMs;
    _scan.duration = Duration(milliseconds: math.max(1, ms));
    _scan.forward();
  }

  void _holdEnd() {
    if (_fired || !_scanning) return;
    final v = _scan.value;
    _scan.animateBack(0, duration: Duration(milliseconds: (140 + 380 * v).round()), curve: Curves.easeOut).whenComplete(() {
      if (!mounted || _fired) return;
      _scan.value = 0;
      _scanning = false;
    });
  }

  /// Plays the whole scan by itself (settings preview).
  Future<void> scanWith(ScanEffect? e) async {
    if (_busy || _scanning || _edit) return;
    _scanning = true;
    _fired = false;
    setState(() => _fx = e ?? Prefs.i.lockScan);
    Haptic.tap();
    _scan.duration = Duration(milliseconds: math.max(700, Prefs.i.lockHoldMs));
    await _scan.forward(from: 0);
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
        final inPreviewThumb = widget.preview && !widget.startEditing;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: _edit || _busy ? null : (inPreviewThumb ? _openEditor : () {
            Haptic.medium();
            setState(() => _edit = true);
          }),
          onDoubleTap: inPreviewThumb ? _openEditor : null,
          onVerticalDragUpdate: !p.lockSwipe || widget.preview || _edit ? null : (d) => _drag = (_drag - d.delta.dy).clamp(0.0, 400.0).toDouble(),
          onVerticalDragEnd: !p.lockSwipe || widget.preview || _edit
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
    final e = Curves.easeInOutCubic.transform(t);
    final o = Offset(size.width * _origin.dx, size.height * _origin.dy);
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    var opacity = 1.0, blur = 0.0, scale = 1.0, dy = 0.0, dx = 0.0;
    var clip = _ClipKind.none;
    var r = 0.0;
    CustomPainter? over;
    var second = false;
    if (t > 0) {
      switch (_anim) {
        case UnlockAnim.ripple:
        case UnlockAnim.iris:
          r = maxR * Curves.easeOutCubic.transform(t);
          clip = _ClipKind.hole;
          over = _anim == UnlockAnim.ripple ? _RipplePainter(o, maxR, t) : _RingPainter(o, r, 1 - t);
        case UnlockAnim.curtain:
          clip = _ClipKind.left;
          dx = -size.width / 2 * e;
          second = true;
        case UnlockAnim.slideUp:
          opacity = (1 - math.max(0.0, (t - .6) / .4)).clamp(0.0, 1.0).toDouble();
          dy = -size.height * Curves.easeInCubic.transform(t);
        case UnlockAnim.zoom:
          opacity = (1 - e).clamp(0.0, 1.0).toDouble();
          blur = 18 * e;
          scale = 1 + 1.1 * e;
        case UnlockAnim.dissolve:
          opacity = (1 - e).clamp(0.0, 1.0).toDouble();
          blur = 34 * e;
        case UnlockAnim.eclipse:
          final grow = Curves.easeIn.transform((t / .5).clamp(0.0, 1.0).toDouble());
          final fade = ((t - .5) / .5).clamp(0.0, 1.0).toDouble();
          opacity = t < .5 ? 1.0 : 0.0;
          over = _EclipsePainter(o, maxR * grow, fade, t);
      }
    }
    Widget layer(Widget c, _ClipKind k, double tx) => ClipPath(
          clipper: k == _ClipKind.none ? null : _ShapeClipper(k, o, r),
          clipBehavior: k == _ClipKind.none ? Clip.none : Clip.antiAlias,
          child: Opacity(
            opacity: opacity,
            child: ImageFiltered(
              enabled: blur > 0,
              imageFilter: ui.ImageFilter.blur(sigmaX: blur + .01, sigmaY: blur + .01),
              child: Transform(alignment: Alignment.center, transform: Matrix4.identity()..translate(tx, dy)..scale(scale), child: c),
            ),
          ),
        );
    return Stack(fit: StackFit.expand, children: <Widget>[
      layer(child, clip, dx),
      second ? layer(child, _ClipKind.right, -dx) : const SizedBox.shrink(),
      over == null ? const SizedBox.shrink() : IgnorePointer(child: CustomPaint(painter: over)),
    ]);
  }

  // ── lock content ──
  Widget _content(Size size, EdgeInsets pad, Prefs p) {
    final cardTop = size.height * .6;
    const us = .8; // bottom controls are fixed, like the reference
    final fpBottom = pad.bottom + (p.lockShortcuts ? 130 : 50) + (_hasPass && !widget.preview ? 26 : 0);
    final fpTop = size.height - fpBottom - 96 * us;
    final nh = 112 * p.lockNotifScale;
    final wBottom = p.lockWidgets.isNotEmpty ? _widgetTop(size, pad, p) + p.lockWidgetsH + 8 : 0.0;
    final nAuto = math.max(pad.top + 40, math.min(math.max(cardTop, wBottom), fpTop - nh - 10));
    final nTop = p.lockNotifY >= 0 ? (size.height * p.lockNotifY).clamp(pad.top + 40, size.height - nh - 20).toDouble() : nAuto;
    final wTop = _widgetTop(size, pad, p);
    _fpOrigin = Offset(.5, (size.height - pad.bottom - (p.lockShortcuts ? 130 : 50) - (_hasPass && !widget.preview ? 26 : 0) - 48 * us) / size.height);
    return Stack(fit: StackFit.expand, children: <Widget>[
      const WallpaperLayer(),
      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Colors.black.withAlpha(30), Colors.transparent, Colors.black.withAlpha(110)]))))
      ,
      _TimeBlock(shine: _shine, size: size, pad: pad, editing: _edit),
      if (p.lockWidgets.isNotEmpty)
        Positioned(
          left: 20,
          right: 20,
          top: wTop,
          height: p.lockWidgetsH,
          child: _Movable(
            editing: _edit,
            onMove: (d, _) {
              p.lockWidgetsAuto = false;
              p.lockWidgetsY = ((wTop + d.dy) / size.height).clamp(.05, .85).toDouble();
            },
            onResize: (d) => p.lockWidgetsH = (p.lockWidgetsH + d.dy).clamp(60.0, 200.0).toDouble(),
            child: _widgetRow(p),
          ),
        ),
      if (p.lockNotifs)
        Positioned(
          left: (size.width - (size.width - 28) * p.lockNotifW) / 2,
          width: (size.width - 28) * p.lockNotifW,
          top: nTop,
          height: nh,
          child: _Movable(
            editing: _edit,
            onMove: (d, _) => p.lockNotifY = ((nTop + d.dy) / size.height).clamp(.05, .9).toDouble(),
            onResize: (d) {
              p.lockNotifW = (p.lockNotifW + d.dx * 2 / size.width).clamp(.5, 1.0).toDouble();
              p.lockNotifScale = (p.lockNotifScale + d.dy / 140).clamp(.5, 1.6).toDouble();
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _edit || widget.preview ? null : () => setState(() => _notifPage = true),
              onVerticalDragEnd: _edit || widget.preview
                  ? null
                  : (d) {
                      if ((d.primaryVelocity ?? 0) > 120) {
                        Haptic.light();
                        setState(() => _notifPage = true);
                      }
                    },
              child: FittedBox(fit: BoxFit.fill, child: SizedBox(width: size.width - 28, height: 112, child: _NotifStack(apps: widget.apps))),
            ),
          ),
        ),
      if (_edit) _editBar(pad),
      if (p.lockFingerprint || (!p.lockSwipe && !_hasPass))
        Positioned(
          left: 0,
          right: 0,
          bottom: fpBottom,
          child: Center(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _holdStart(),
              onPointerUp: (_) => _holdEnd(),
              onPointerCancel: (_) => _holdEnd(),
              child: AnimatedBuilder(
                animation: _scan,
                builder: (context, _) {
                  final v = _scan.value;
                  final col = scanEffectColor(_fx);
                  return SizedBox(
                    width: 96 * us,
                    height: 96 * us,
                    child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: <Widget>[

                      if (v > 0) Positioned(left: -120 * us, top: -120 * us, width: 336 * us, height: 336 * us, child: IgnorePointer(child: CustomPaint(painter: ScanEffectPainter(_fx, v)))),
                      Transform.scale(scale: 1 + .1 * Curves.easeOut.transform(v), child: Icon(Icons.fingerprint_rounded, size: 70 * us, color: Color.lerp(Colors.white, col, Curves.easeOut.transform(v)))),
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
          bottom: pad.bottom + (p.lockShortcuts ? 106 : 22),
          child: Center(
            child: GestureDetector(
              onTap: () => setState(() => _keypad = true),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(18)), child: const Text('Enter passcode', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, decoration: TextDecoration.none))),
            ),
          ),
        ),
      if (p.lockShortcuts) Positioned(left: 22, right: 22, bottom: pad.bottom + 28, child: Transform.scale(scale: us, alignment: Alignment.bottomCenter, child: _shortcuts())),
      if (_notifPage && !widget.preview) Positioned.fill(child: _NotifPage(apps: widget.apps, onClose: () => setState(() => _notifPage = false))),
      if (_keypad && !widget.preview)
        Positioned.fill(
          child: Stack(fit: StackFit.expand, children: <Widget>[
            ClipRect(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: Container(color: Colors.black.withAlpha(110)))),
            Padding(
              padding: EdgeInsets.fromLTRB(0, pad.top + 70, 0, pad.bottom + 18),
              child: PasscodePad(
                title: 'Enter passcode',
                onCancel: () => setState(() => _keypad = false),
                lockProbe: LockPasscode.i.lockedFor,
                onSubmit: (pin) async {
                  if (await LockPasscode.i.verify(pin)) return const PadResult(true);
                  final l = await LockPasscode.i.lockedFor();
                  final left = await LockPasscode.i.triesLeft();
                  return PadResult(false, l > 0 ? 'Too many attempts' : 'Wrong passcode · $left tries left', l);
                },
                onDone: () {
                  setState(() => _keypad = false);
                  _origin = const Offset(.5, .6);
                  play(Prefs.i.lockAnim);
                },
              ),
            ),
          ]),
        ),
    ]);
  }

  double _widgetTop(Size size, EdgeInsets pad, Prefs p) {
    if (!p.lockWidgetsAuto) return (size.height * p.lockWidgetsY).clamp(pad.top + 40, size.height - 260).toDouble();
    final k = p.lockClockSize;
    final manual = p.lockClockY >= 0 ? size.height * p.lockClockY : null;
    final bottom = switch (p.lockClock) {
      LockClockStyle.glass => (manual ?? pad.top + 110) + size.height * .4 * k,
      LockClockStyle.wide => (manual ?? pad.top + 120) + 104 * k * 1.1,
      LockClockStyle.minimal => (manual ?? pad.top + 130) + 96 * k,
      LockClockStyle.bold => (manual ?? pad.top + 90) + 234 * k,
      LockClockStyle.analog => (manual ?? pad.top + 130) + math.min(size.width * .62, 260.0) * k,
    };
    return (bottom + 14).clamp(pad.top + 40, size.height - 260).toDouble();
  }

  Widget _widgetRow(Prefs p) {
    final kinds = p.lockWidgets.where(kLockWidgetKinds.contains).take(3).toList();
    final cfgAll = p.lockWidgetCfg;
    return Row(children: <Widget>[
      for (var i = 0; i < kinds.length; i++) ...<Widget>[
        if (i > 0) SizedBox(width: p.lockWidgetsGap),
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
  const _TimeBlock({required this.shine, required this.size, required this.pad, this.editing = false});
  final bool editing;
  final Animation<double> shine;
  final Size size;
  final EdgeInsets pad;
  @override
  State<_TimeBlock> createState() => _TimeBlockState();
}

/// While editing, wraps an item in a dashed-look frame that follows the finger.
class _Movable extends StatelessWidget {
  const _Movable({required this.editing, required this.onMove, required this.child, this.onResize});
  final bool editing;
  final void Function(Offset delta, double width) onMove;
  /// Called with the drag delta of the corner handle (right/down = bigger).
  final void Function(Offset delta)? onResize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!editing) return child;
    return Stack(clipBehavior: Clip.none, children: <Widget>[
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => Haptic.light(),
        onPanUpdate: (d) => onMove(d.delta, context.size?.width ?? 0.0),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: Colors.white.withAlpha(14), border: Border.all(color: Colors.white.withAlpha(150), width: 1.4)),
          child: child,
        ),
      ),
      if (onResize != null)
        Positioned(
          right: 0,
          bottom: 0,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => Haptic.light(),
            onPanUpdate: (d) => onResize!(d.delta),
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x66000000), blurRadius: 6)]),
                child: const Icon(Icons.open_in_full_rounded, size: 13, color: Colors.black87),
              ),
            ),
          ),
        ),
    ]);
  }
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
        final ff = p.lockFont == 'sans-serif' ? null : p.lockFont;
        switch (p.lockClock) {
          case LockClockStyle.glass:
            final dh = size.height * .4 * p.lockClockSize;
            final dw = math.min((size.width - 56) / 4.6, dh / 3.4);
            clock = _GlassDigits(text: hhmm, dw: dw, dh: dh, color: color, glass: p.lockGlass, shine: widget.shine);
            top = widget.pad.top + 110;
            break;
          case LockClockStyle.wide:
            clock = _gradientText('${_2(now.hour)}:${_2(now.minute)}', 104 * p.lockClockSize, FontWeight.w700, color, ff);
            top = widget.pad.top + 120;
            break;
          case LockClockStyle.minimal:
            clock = Text('${_2(now.hour)}:${_2(now.minute)}', style: TextStyle(color: Colors.white, fontSize: 96 * p.lockClockSize, fontWeight: FontWeight.w200, fontFamily: ff, decoration: TextDecoration.none, height: 1));
            top = widget.pad.top + 130;
            break;
          case LockClockStyle.bold:
            clock = Column(children: <Widget>[_gradientText(_2(now.hour), 130 * p.lockClockSize, FontWeight.w900, color, ff), Transform.translate(offset: Offset(0, -26 * p.lockClockSize), child: _gradientText(_2(now.minute), 130 * p.lockClockSize, FontWeight.w900, Colors.white, ff))]);
            top = widget.pad.top + 90;
            break;
          case LockClockStyle.analog:
            final s = math.min(size.width * .62, 260.0) * p.lockClockSize;
            clock = SizedBox(width: s, height: s, child: CustomPaint(painter: _AnalogLock(now, color)));
            top = widget.pad.top + 130;
            break;
        }
        if (p.lockClockY >= 0) top = size.height * p.lockClockY;
        final dateTop = p.lockDateY >= 0 ? size.height * p.lockDateY : math.max(widget.pad.top + 20, top - 34);
        final clockTop = top;
        void moveClock(Offset d, double w0) {
          final w = w0 > 0 ? w0 : size.width * .6;
          final room = math.max(1.0, (size.width - w) / 2);
          p.lockClockX = (p.lockClockX + d.dx / room).clamp(-1.0, 1.0).toDouble();
          p.lockClockY = ((clockTop + d.dy) / size.height).clamp(.02, .85).toDouble();
        }

        void moveDate(Offset d, double w0) {
          final w = w0 > 0 ? w0 : 160.0;
          final room = math.max(1.0, (size.width - 36 - w) / 2);
          p.lockDateX = (p.lockDateX + d.dx / room).clamp(-1.0, 1.0).toDouble();
          p.lockDateY = ((dateTop + d.dy) / size.height).clamp(.02, .9).toDouble();
        }

        return Stack(fit: StackFit.expand, children: <Widget>[
          if (p.lockShowDate)
            Positioned(
              top: dateTop,
              left: 0,
              right: 0,
              child: Align(
                alignment: Alignment(p.lockDateX, 0),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: _Movable(
                    editing: widget.editing,
                    onMove: moveDate,
                    onResize: (d) => p.lockDateSize = (p.lockDateSize + (d.dx + d.dy) / 14).clamp(12.0, 40.0).toDouble(),
                    child: Text(date, style: TextStyle(color: Color(p.lockDateColor), fontSize: p.lockDateSize, fontWeight: FontWeight.w700, fontFamily: ff, decoration: TextDecoration.none, shadows: const <Shadow>[Shadow(blurRadius: 10, color: Color(0x66000000))])),
                  ),
                ),
              ),
            ),
          Positioned(
            top: top,
            left: 0,
            right: 0,
            child: Align(
              alignment: Alignment(p.lockClockX, 0),
              child: _Movable(editing: widget.editing, onMove: moveClock, onResize: (d) {
                  p.lockClockW = (p.lockClockW + d.dx / 260).clamp(.5, 1.6).toDouble();
                  p.lockClockSize = (p.lockClockSize + d.dy / 380).clamp(.4, 1.6).toDouble();
                },
                child: Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(p.lockClockW, 1, 1), child: clock),
              ),
            ),
          ),
        ]);
      },
    );
  }

  Widget _gradientText(String t, double fs, FontWeight w, Color c, [String? ff]) => ShaderMask(
        shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Colors.white, c]).createShader(r),
        child: Text(t, style: TextStyle(color: Colors.white, fontSize: fs, fontWeight: w, fontFamily: ff, height: 1, decoration: TextDecoration.none, shadows: const <Shadow>[Shadow(blurRadius: 24, color: Color(0x55000000))])),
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

/// Full-height notification list: the lock screen blurs behind it. Swipe it up (or tap outside) to close.
class _NotifPage extends StatefulWidget {
  const _NotifPage({required this.apps, required this.onClose});
  final List<LauncherApp> apps;
  final VoidCallback onClose;
  @override
  State<_NotifPage> createState() => _NotifPageState();
}

class _NotifPageState extends State<_NotifPage> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 380))..forward();
  double _pull = 0;
  bool _closing = false;

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    await _a.reverse();
    if (mounted) widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final lite = Prefs.i.lite;
    return AnimatedBuilder(
      animation: _a,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_a.value);
        return Stack(fit: StackFit.expand, children: <Widget>[
          GestureDetector(
            onTap: _close,
            child: lite
                ? ColoredBox(color: Colors.black.withAlpha((200 * t).round()))
                : ClipRect(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 30 * t + .01, sigmaY: 30 * t + .01), child: ColoredBox(color: Colors.black.withAlpha((120 * t).round())))),
          ),
          Opacity(opacity: t, child: Transform.translate(offset: Offset(0, (1 - t) * 60), child: child)),
        ]);
      },
      child: ListenableBuilder(
        listenable: NotificationHub.i,
        builder: (context, _) {
          final items = NotificationHub.i.items.where((n) => !n.ongoing).toList().reversed.toList();
          return Padding(
            padding: EdgeInsets.fromLTRB(14, top + 18, 14, bottom + 14),
            child: Column(children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) < -150) _close();
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 4, 12),
                  child: Row(children: <Widget>[
                    const Text('Notifications', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, decoration: TextDecoration.none)),
                    const Spacer(),
                    if (items.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          Haptic.tap();
                          NotificationHub.i.clear();
                        },
                        child: Container(width: 38, height: 38, decoration: BoxDecoration(color: Colors.white.withAlpha(36), shape: BoxShape.circle), child: const Icon(Icons.close_rounded, color: Colors.white, size: 20)),
                      ),
                  ]),
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('No notifications', style: TextStyle(color: Colors.white70, fontSize: 16, decoration: TextDecoration.none)))
                    : NotificationListener<OverscrollNotification>(
                        onNotification: (n) {
                          if (n.overscroll > 0 && n.dragDetails != null) {
                            _pull += n.overscroll;
                            if (_pull > 70) _close();
                          }
                          return false;
                        },
                        child: ListView.separated(
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.zero,
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final n = items[i];
                            final app = NotificationHub.i.appFor(n.packageName);
                            return GestureDetector(
                              onTap: () {
                                Haptic.tap();
                                NotificationHub.i.open(n);
                              },
                              child: LiquidGlass(
                                radius: 26,
                                level: GlassLevel.card,
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                                    AppIcon(app: app, size: 44, shadow: false),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                                        Text(n.title.isEmpty ? n.appName : n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800, decoration: TextDecoration.none)),
                                        const SizedBox(height: 2),
                                        Text(Prefs.i.islandHideContent ? 'Notification' : n.text, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.25, decoration: TextDecoration.none)),
                                      ]),
                                    ),
                                  ]),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
              Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white.withAlpha(150), size: 26)),
            ]),
          );
        },
      ),
    );
  }
}

// ───────────────────────── painters / clippers ─────────────────────────
enum _ClipKind { none, hole, left, right }

class _ShapeClipper extends CustomClipper<Path> {
  _ShapeClipper(this.k, this.c, this.r);
  final _ClipKind k;
  final Offset c;
  final double r;
  @override
  Path getClip(Size s) {
    switch (k) {
      case _ClipKind.hole:
        return Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & s)
          ..addOval(Rect.fromCircle(center: c, radius: r));
      case _ClipKind.left:
        return Path()..addRect(Rect.fromLTWH(0, 0, s.width / 2, s.height));
      case _ClipKind.right:
        return Path()..addRect(Rect.fromLTWH(s.width / 2, 0, s.width / 2, s.height));
      case _ClipKind.none:
        return Path()..addRect(Offset.zero & s);
    }
  }

  @override
  bool shouldReclip(covariant _ShapeClipper old) => old.r != r || old.c != c || old.k != k;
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

