import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../core/prefs.dart';

/// Loads the lens shader, decides how many shader surfaces may be alive per tier,
/// and watches frame times to drop quality automatically on weak devices.
class GlassEngine {
  static ui.FragmentProgram? program;
  static bool _loading = false;
  static final ValueNotifier<bool> ready = ValueNotifier<bool>(false);
  static int _surfaces = 0;

  static bool get shaderSupported {
    try {
      return ui.ImageFilter.isShaderFilterSupported;
    } catch (_) {
      return false;
    }
  }

  static Future<void> init() async {
    if (_loading) return;
    _loading = true;
    try {
      program = await ui.FragmentProgram.fromAsset('shaders/glass_lens.frag');
      ready.value = true;
    } catch (_) {
      program = null;
    }
    GlassGovernor.start();
  }

  static int budget(GlassTier t) {
    switch (t) {
      case GlassTier.light:
        return 0;
      case GlassTier.medium:
        return 5;
      case GlassTier.ultra:
        return 12;
    }
  }

  static bool tryAcquire(GlassTier t) {
    if (_surfaces >= budget(t)) return false;
    _surfaces++;
    return true;
  }

  static void release() {
    if (_surfaces > 0) _surfaces--;
  }
}

/// A single shared clock for animated (flow) glass so only one ticker runs.
class GlassClock {
  static final ValueNotifier<double> time = ValueNotifier<double>(0);
  static Ticker? _ticker;
  static int _users = 0;

  static void acquire() {
    _users++;
    if (_ticker == null) {
      final t = Ticker((d) => time.value = d.inMicroseconds / 1e6);
      _ticker = t;
      t.start();
    }
  }

  static void release() {
    _users--;
    if (_users <= 0) {
      _users = 0;
      _ticker?.dispose();
      _ticker = null;
    }
  }
}

/// Drops the glass tier one step when too many frames are slow.
class GlassGovernor {
  static bool _started = false;
  static int _janky = 0;
  static int _total = 0;
  static final ValueNotifier<String?> notice = ValueNotifier<String?>(null);

  static void start() {
    if (_started) return;
    _started = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  static void _onTimings(List<ui.FrameTiming> timings) {
    final p = Prefs.i;
    if (!p.glassAdaptive || p.autoLite) {
      _janky = 0;
      _total = 0;
      return;
    }
    for (final f in timings) {
      _total++;
      if (f.rasterDuration.inMilliseconds > 22 || f.buildDuration.inMilliseconds > 22) _janky++;
    }
    if (_total >= 150) {
      final ratio = _janky / _total;
      _janky = 0;
      _total = 0;
      if (ratio > .35 && p.effectiveTier == GlassTier.light) {
        p.autoLite = true;
        notice.value = 'Lite mode turned on to keep things smooth';
      } else if (ratio > .35) {
        final next = p.effectiveTier == GlassTier.ultra ? GlassTier.medium : GlassTier.light;
        p.capTier(next);
        notice.value = 'Glass quality lowered to ${next.name} to keep things smooth';
      }
    }
  }
}

@immutable
class GlassParams {
  const GlassParams({
    required this.refraction,
    required this.bezel,
    required this.dispersion,
    required this.specular,
    required this.lightAngle,
    required this.blur,
    required this.tint,
    required this.tintColor,
    required this.saturation,
    required this.flow,
    required this.touchLens,
    this.curve = .6,
    this.shade = .5,
    this.magnify = .3,
  });

  final double refraction;
  final double bezel;
  final double dispersion;
  final double specular;
  final double lightAngle;
  final double blur;
  final double tint;
  final Color tintColor;
  final double saturation;
  final double flow;
  final bool touchLens;
  final double curve;
  final double shade;
  final double magnify;

  factory GlassParams.fromPrefs(Prefs p) => GlassParams(
        refraction: p.glassRefraction,
        bezel: p.glassBezel,
        dispersion: p.glassDispersion,
        specular: p.glassSpecular,
        lightAngle: p.glassLightAngle,
        blur: p.glassBlur,
        tint: p.glassTint,
        tintColor: Color(p.glassTintColor),
        saturation: p.glassSaturation,
        flow: p.glassFlow,
        touchLens: p.glassTouchLens,
        curve: p.glassCurve,
        shade: p.glassShade,
        magnify: p.glassMagnify,
      );
}
