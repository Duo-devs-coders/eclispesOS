import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';

const TextStyle _w = TextStyle(color: Colors.white, decoration: TextDecoration.none, fontWeight: FontWeight.w600);

/// Island control panel: Apple-style fat sliders for brightness / volume,
/// plus round toggles (flashlight) and a stopwatch. Each is switchable in Settings.
class ControlsPanel extends StatelessWidget {
  const ControlsPanel({super.key});

  static bool get any => Prefs.i.fnBrightness || Prefs.i.fnVolume || Prefs.i.fnTorch || Prefs.i.fnStopwatch;

  static double height() {
    final p = Prefs.i;
    var h = 32.0;
    if (p.fnBrightness) h += 64;
    if (p.fnVolume) h += 64;
    if (p.fnTorch || p.fnStopwatch) h += 84;
    return h < 100 ? 100.0 : h;
  }

  @override
  Widget build(BuildContext context) {
    final p = Prefs.i;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
        if (p.fnBrightness) const Padding(padding: EdgeInsets.only(bottom: 8), child: _FatSlider(icon: Icons.wb_sunny_rounded, iconLow: Icons.wb_sunny_outlined, brightness: true)),
        if (p.fnVolume) const Padding(padding: EdgeInsets.only(bottom: 8), child: _FatSlider(icon: Icons.volume_up_rounded, iconLow: Icons.volume_mute_rounded, brightness: false)),
        if (p.fnTorch || p.fnStopwatch)
          Row(children: <Widget>[
            if (p.fnTorch) const _TorchTile(),
            if (p.fnTorch && p.fnStopwatch) const SizedBox(width: 10),
            if (p.fnStopwatch) const Expanded(child: _StopwatchTile()),
          ]),
      ]),
    );
  }
}

class _FatSlider extends StatefulWidget {
  const _FatSlider({required this.icon, required this.iconLow, required this.brightness});
  final IconData icon;
  final IconData iconLow;
  final bool brightness;
  @override
  State<_FatSlider> createState() => _FatSliderState();
}

class _FatSliderState extends State<_FatSlider> {
  double _v = .5;
  bool _drag = false;
  double _last = -1;

  @override
  void initState() {
    super.initState();
    (widget.brightness ? Native.getBrightness() : Native.getVolume()).then((v) {
      if (mounted) setState(() => _v = v.clamp(0.0, 1.0).toDouble());
    });
  }

  void _set(double x, double w) {
    final v = (x / w).clamp(0.0, 1.0).toDouble();
    if ((v == 0 || v == 1) && _last != v) Haptic.light();
    _last = v;
    setState(() => _v = v);
    widget.brightness ? Native.setBrightness(v) : Native.setVolume(v);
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
          scale: _drag ? 1.03 : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutBack,
          child: Container(
            height: 56,
            decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(22)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(children: <Widget>[
                Positioned(left: 0, top: 0, bottom: 0, width: w * _v, child: const ColoredBox(color: Colors.white)),
                Positioned(
                  left: 16,
                  top: 0,
                  bottom: 0,
                  child: Icon(_v < .08 ? widget.iconLow : widget.icon, size: 26, color: _v > .1 ? Colors.black.withAlpha(200) : Colors.white70),
                ),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

bool _torchOn = false;

class _TorchTile extends StatefulWidget {
  const _TorchTile();
  @override
  State<_TorchTile> createState() => _TorchTileState();
}

class _TorchTileState extends State<_TorchTile> {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        Haptic.medium();
        final want = !_torchOn;
        final ok = await Native.setTorch(want);
        if (ok || !want) _torchOn = want;
        if (mounted) setState(() {});
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 64,
        height: 64,
        decoration: BoxDecoration(shape: BoxShape.circle, color: _torchOn ? Colors.white : Colors.white.withAlpha(36)),
        child: Icon(Icons.flashlight_on_rounded, size: 28, color: _torchOn ? Colors.black : Colors.white),
      ),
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
