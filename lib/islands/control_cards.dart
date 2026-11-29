import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import 'island_controller.dart';

const TextStyle _w = TextStyle(color: Colors.white, decoration: TextDecoration.none, fontWeight: FontWeight.w600);

/// Island control cards. Brightness, volume and the flashlight each get their own
/// card (their own kind of island notification). The panel only holds a stopwatch,
/// a voice recorder and shortcuts that open those cards.
class ControlsPanel extends StatelessWidget {
  const ControlsPanel({super.key, this.id = 'ctl'});
  final String id;

  static bool get any => Prefs.i.fnBrightness || Prefs.i.fnVolume || Prefs.i.fnTorch || Prefs.i.fnStopwatch || Prefs.i.fnRecorder;

  static double heightFor(String id) {
    switch (id) {
      case 'ctl_torch':
        return 138.0;
      case 'ctl_bright':
      case 'ctl_vol':
        return 118.0;
    }
    final p = Prefs.i;
    var h = 32.0;
    if (p.fnTorch || p.fnBrightness || p.fnVolume) h += 74;
    if (p.fnStopwatch) h += 74;
    if (p.fnRecorder) h += 74;
    return h < 110 ? 110.0 : h;
  }

  @override
  Widget build(BuildContext context) {
    switch (id) {
      case 'ctl_torch':
        return const _TorchCard();
      case 'ctl_bright':
        return const _LevelCard(kind: _LevelKind.brightness);
      case 'ctl_vol':
        return const _LevelCard(kind: _LevelKind.volume);
    }
    final p = Prefs.i;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
        if (p.fnTorch || p.fnBrightness || p.fnVolume)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
              if (p.fnTorch) _Shortcut(icon: Icons.flashlight_on_rounded, label: 'Light', color: const Color(0xFFFFD60A), onTap: IslandController.i.showTorch),
              if (p.fnBrightness) _Shortcut(icon: Icons.wb_sunny_rounded, label: 'Brightness', color: const Color(0xFFFF9F0A), onTap: IslandController.i.showBrightness),
              if (p.fnVolume) _Shortcut(icon: Icons.volume_up_rounded, label: 'Volume', color: const Color(0xFF0A84FF), onTap: IslandController.i.showVolume),
            ]),
          ),
        if (p.fnStopwatch) const Padding(padding: EdgeInsets.only(bottom: 10), child: _StopwatchTile()),
        if (p.fnRecorder) const _RecorderTile(),
      ]),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 64,
          width: 96,
          decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(22)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(label, style: _w.copyWith(fontSize: 11.5)),
          ]),
        ),
      );
}

/// Draws a sun / light burst whose rays grow with [v].
class _RayPainter extends CustomPainter {
  _RayPainter(this.v, this.color);
  final double v;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final core = r * (.34 + .1 * v);
    canvas.drawCircle(c, core, Paint()..color = color.withAlpha((120 + 135 * v).round().clamp(0, 255)));
    final p = Paint()
      ..color = color.withAlpha((70 + 185 * v).round().clamp(0, 255))
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + v * .5;
      final r0 = core + 4;
      final r1 = core + 4 + (r - core - 6) * (.25 + .75 * v);
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * r0, c + Offset(math.cos(a), math.sin(a)) * r1, p);
    }
  }

  @override
  bool shouldRepaint(_RayPainter o) => o.v != v || o.color != color;
}

/// Apple-style fat bar. [steps] > 1 snaps to that many notches.
class _LevelBar extends StatefulWidget {
  const _LevelBar({required this.value, required this.onChanged, required this.colors, this.steps = 0});
  final double value;
  final ValueChanged<double> onChanged;
  final List<Color> colors;
  final int steps;
  @override
  State<_LevelBar> createState() => _LevelBarState();
}

class _LevelBarState extends State<_LevelBar> {
  bool _drag = false;
  double _last = -1;

  void _set(double x, double w) {
    var v = (x / w).clamp(0.0, 1.0).toDouble();
    if (widget.steps > 1) v = (v * widget.steps).round() / widget.steps;
    if (v != _last) {
      if (widget.steps > 1 || v == 0 || v == 1) Haptic.light();
      _last = v;
      widget.onChanged(v);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _set(d.localPosition.dx, w),
        onHorizontalDragStart: (_) => setState(() => _drag = true),
        onHorizontalDragUpdate: (d) => _set(d.localPosition.dx, w),
        onHorizontalDragEnd: (_) => setState(() => _drag = false),
        child: AnimatedScale(
          scale: _drag ? 1.04 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.elasticOut,
          child: Container(
            height: 56,
            decoration: BoxDecoration(color: Colors.white.withAlpha(34), borderRadius: BorderRadius.circular(22)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(children: <Widget>[
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: widget.value.clamp(0.0, 1.0).toDouble()),
                      duration: Duration(milliseconds: _drag ? 40 : 260),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => FractionallySizedBox(
                        widthFactor: v.clamp(0.0, 1.0).toDouble(),
                        heightFactor: 1,
                        child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: widget.colors))),
                      ),
                    ),
                  ),
                ),
                if (widget.steps > 1)
                  for (var i = 1; i < widget.steps; i++) Positioned(left: w * i / widget.steps - 1, top: 18, bottom: 18, width: 2, child: DecoratedBox(decoration: BoxDecoration(color: Colors.black.withAlpha(60), borderRadius: BorderRadius.circular(1)))),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

enum _LevelKind { brightness, volume }

class _LevelCard extends StatefulWidget {
  const _LevelCard({required this.kind});
  final _LevelKind kind;
  @override
  State<_LevelCard> createState() => _LevelCardState();
}

class _LevelCardState extends State<_LevelCard> {
  double _v = .5;

  bool get _b => widget.kind == _LevelKind.brightness;

  @override
  void initState() {
    super.initState();
    (_b ? Native.getBrightness() : Native.getVolume()).then((v) {
      if (mounted) setState(() => _v = v.clamp(0.0, 1.0).toDouble());
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = _b ? const Color(0xFFFFD60A) : const Color(0xFF0A84FF);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
        Row(children: <Widget>[
          Text(_b ? 'Brightness' : 'Volume', style: _w.copyWith(fontSize: 15)),
          const Spacer(),
          Text('${(_v * 100).round()}%', style: _w.copyWith(fontSize: 15, color: Colors.white70, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: 10),
        Row(children: <Widget>[
          SizedBox(
            width: 46,
            height: 46,
            child: _b
                ? TweenAnimationBuilder<double>(tween: Tween<double>(end: _v), duration: const Duration(milliseconds: 260), curve: Curves.easeOutBack, builder: (context, v, _) => CustomPaint(painter: _RayPainter(v.clamp(0.0, 1.0).toDouble(), color)))
                : AnimatedScale(scale: .85 + .3 * _v, duration: const Duration(milliseconds: 240), curve: Curves.elasticOut, child: Icon(_v < .02 ? Icons.volume_off_rounded : (_v < .4 ? Icons.volume_down_rounded : Icons.volume_up_rounded), color: color, size: 34)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _LevelBar(
              value: _v,
              colors: _b ? const <Color>[Color(0xFFFFE680), Color(0xFFFFFFFF)] : const <Color>[Color(0xFF7CC2FF), Color(0xFFFFFFFF)],
              onChanged: (v) {
                setState(() => _v = v);
                _b ? Native.setBrightness(v) : Native.setVolume(v);
              },
            ),
          ),
        ]),
      ]),
    );
  }
}

int _torchLevel = 0;

class _TorchCard extends StatefulWidget {
  const _TorchCard();
  @override
  State<_TorchCard> createState() => _TorchCardState();
}

class _TorchCardState extends State<_TorchCard> {
  int _max = 1;

  int get _steps => math.max(1, math.min(4, _max));

  @override
  void initState() {
    super.initState();
    Native.torchMax().then((m) {
      if (mounted) setState(() => _max = m);
    });
  }

  Future<void> _apply(int step) async {
    final native = step <= 0 ? 0 : ((step * _max) / _steps).ceil().clamp(1, _max).toInt();
    final ok = await Native.setTorchLevel(native);
    if (ok || step == 0) _torchLevel = step;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    const warm = Color(0xFFFFD60A);
    final v = _torchLevel / _steps;
    final on = _torchLevel > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
        Row(children: <Widget>[
          Text('Flashlight', style: _w.copyWith(fontSize: 15)),
          const Spacer(),
          AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: Text(on ? (_steps > 1 ? 'Level $_torchLevel of $_steps' : 'On') : 'Off', key: ValueKey<int>(_torchLevel), style: _w.copyWith(fontSize: 14, color: on ? warm : Colors.white54))),
        ]),
        const SizedBox(height: 10),
        Row(children: <Widget>[
          GestureDetector(
            onTap: () {
              Haptic.medium();
              _apply(on ? 0 : _steps);
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: v),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutBack,
              builder: (context, g, _) {
                final gg = g.clamp(0.0, 1.0).toDouble();
                return SizedBox(
                  width: 62,
                  height: 62,
                  child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: <Widget>[
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.lerp(Colors.white.withAlpha(34), warm, gg),
                        boxShadow: <BoxShadow>[BoxShadow(color: warm.withAlpha((200 * gg).round()), blurRadius: 8 + 30 * gg, spreadRadius: 2 * gg)],
                      ),
                    ),
                    Positioned.fill(child: CustomPaint(painter: _RayPainter(gg, on ? warm : Colors.transparent))),
                    Icon(on ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded, size: 26, color: on ? Colors.black87 : Colors.white),
                  ]),
                );
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _steps > 1
                ? _LevelBar(value: v, steps: _steps, colors: const <Color>[Color(0xFFFFE680), Color(0xFFFFFFFF)], onChanged: (x) => _apply((x * _steps).round()))
                : Container(height: 56, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white.withAlpha(34), borderRadius: BorderRadius.circular(22)), child: Text('This phone has one brightness level', style: _w.copyWith(fontSize: 12.5, color: Colors.white60))),
          ),
        ]),
      ]),
    );
  }
}

bool _recOn = false;
DateTime _recAt = DateTime.fromMillisecondsSinceEpoch(0);

class _RecorderTile extends StatefulWidget {
  const _RecorderTile();
  @override
  State<_RecorderTile> createState() => _RecorderTileState();
}

class _RecorderTileState extends State<_RecorderTile> {
  Timer? _t;
  String _msg = '';

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && _recOn) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _toggle() async {
    Haptic.medium();
    if (_recOn) {
      final path = await Native.recStop();
      _recOn = false;
      _msg = path == null ? 'Could not save' : 'Saved: ${path.split('/').last}';
    } else {
      final r = await Native.recStart();
      if (r == 'ok') {
        _recOn = true;
        _recAt = DateTime.now();
        _msg = '';
      } else if (r == 'permission') {
        _msg = 'Allow the microphone, then tap again';
      } else {
        _msg = 'Recording is not available';
      }
    }
    if (mounted) setState(() {});
  }

  String get _label {
    final s = DateTime.now().difference(_recAt).inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.only(left: 18, right: 8),
      decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(32)),
      child: Row(children: <Widget>[
        Icon(Icons.mic_rounded, color: _recOn ? const Color(0xFFFF453A) : Colors.white70, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(_recOn ? 'Recording  $_label' : (_msg.isEmpty ? 'Voice recorder' : _msg), maxLines: 1, overflow: TextOverflow.ellipsis, style: _w.copyWith(fontSize: _recOn ? 17 : 14, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()])),
        ),
        _Round(icon: _recOn ? Icons.stop_rounded : Icons.fiber_manual_record_rounded, color: const Color(0xFFFF453A), onTap: _toggle),
      ]),
    );
  }
}

final Stopwatch _sw = Stopwatch();

class _StopwatchTile extends StatefulWidget {
  const _StopwatchTile();
  @override
  State<_StopwatchTile> createState() => _StopwatchTileState();
}

class _StopwatchTileState extends State<_StopwatchTile> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (mounted && _sw.isRunning) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String get _label {
    final ms = _sw.elapsedMilliseconds;
    final m = (ms ~/ 60000).toString().padLeft(2, '0');
    final s = ((ms ~/ 1000) % 60).toString().padLeft(2, '0');
    final d = ((ms ~/ 100) % 10).toString();
    return '$m:$s.$d';
  }

  @override
  Widget build(BuildContext context) {
    final run = _sw.isRunning;
    return Container(
      height: 64,
      padding: const EdgeInsets.only(left: 18, right: 8),
      decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(32)),
      child: Row(children: <Widget>[
        Expanded(child: Text(_label, style: _w.copyWith(fontSize: 24, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]))),
        _Round(
          icon: run ? Icons.pause_rounded : Icons.play_arrow_rounded,
          color: run ? const Color(0xFFFF9F0A) : const Color(0xFF34C759),
          onTap: () {
            Haptic.light();
            run ? _sw.stop() : _sw.start();
            setState(() {});
          },
        ),
        const SizedBox(width: 6),
        _Round(
          icon: Icons.replay_rounded,
          color: Colors.white24,
          onTap: () {
            Haptic.light();
            _sw
              ..stop()
              ..reset();
            setState(() {});
          },
        ),
      ]),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.color, required this.onTap});
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(width: 44, height: 44, decoration: BoxDecoration(shape: BoxShape.circle, color: color), child: Icon(icon, color: Colors.white, size: 24)),
      );
}
