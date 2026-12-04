import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const List<String> kCcDefaultTiles = <String>['wifi', 'bluetooth', 'airplane', 'location', 'media', 'brightness', 'volume', 'torch', 'dnd', 'battery', 'notifs', 'glass', 'lock', 'edit'];

enum GlassTier { light, medium, ultra }

enum IconShape { squircle, rounded, circle, square }

enum ExclipseThemeMode { eclipse, midnight, amoled, solar, frost }

enum AnimationIntensity { full, balanced, minimal, off }

enum AppOpenStyle { zoom, bloom, rise, fade, system, none }

enum WallpaperKind { eclipse, aurora, dusk, ocean, ember, mono, image, system }

enum IslandStyle { off, dynamicIsland, peel, corona }

enum PeelSide { left, center, right }

enum ScanEffect { flames, liquid, sparkle, electric, orbit }
enum UnlockAnim { ripple, iris, curtain, slideUp, zoom, dissolve, eclipse }

enum LockClockStyle { glass, wide, minimal, bold, analog }

/// Every user-facing preference. Persisted as one JSON blob, debounced.
class Prefs extends ChangeNotifier {
  Prefs._();
  static final Prefs i = Prefs._();

  static const _key = 'exclipse.prefs.v1';
  final Map<String, dynamic> _m = <String, dynamic>{};
  Timer? _saveTimer;
  bool loaded = false;

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _m
            ..clear()
            ..addAll(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (_) {}
    loaded = true;
    notifyListeners();
  }

  void _schedule() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), () async {
      try {
        final sp = await SharedPreferences.getInstance();
        await sp.setString(_key, jsonEncode(_m));
      } catch (_) {}
    });
  }

  void _put(String k, Object? v) {
    _m[k] = v;
    notifyListeners();
    _schedule();
  }

  double _d(String k, double d) {
    final v = _m[k];
    return v is num ? v.toDouble() : d;
  }

  int _n(String k, int d) {
    final v = _m[k];
    return v is num ? v.toInt() : d;
  }

  bool _b(String k, bool d) {
    final v = _m[k];
    return v is bool ? v : d;
  }

  String? _s(String k) {
    final v = _m[k];
    return v is String ? v : null;
  }

  E _e<E extends Enum>(List<E> values, String k, E d) {
    final v = _m[k];
    if (v is String) {
      for (final e in values) {
        if (e.name == v) return e;
      }
    }
    return d;
  }

  // ───────────── Liquid glass ─────────────
  GlassTier get glassTier => _e(GlassTier.values, 'glassTier', GlassTier.medium);
  set glassTier(GlassTier v) {
    tierCap = null;
    _put('glassTier', v.name);
  }

  /// Set by the performance governor when frames are janky (not persisted).
  GlassTier? tierCap;
  bool get perfMode => _b('perfMode', false);
  /// Set automatically when even the lightest glass is janky (low-end phones).
  bool get autoLite => _b('autoLite', false);
  set autoLite(bool v) => _put('autoLite', v);
  bool get lite => perfMode || autoLite;
  bool get onboarded => _b('onboarded', false);
  set onboarded(bool v) => _put('onboarded', v);
  set perfMode(bool v) => _put('perfMode', v);
  GlassTier get effectiveTier {
    if (lite) return GlassTier.light;
    final cap = tierCap;
    if (cap != null && cap.index < glassTier.index) return cap;
    return glassTier;
  }

  void capTier(GlassTier t) {
    tierCap = t;
    notifyListeners();
  }

  bool get glassAdaptive => _b('glassAdaptive', true);
  set glassAdaptive(bool v) => _put('glassAdaptive', v);
  double get glassRefraction => _d('glassRefraction', .6);
  set glassRefraction(double v) => _put('glassRefraction', v);
  double get glassBezel => _d('glassBezel', 18);
  set glassBezel(double v) => _put('glassBezel', v);
  double get glassDispersion => _d('glassDispersion', .35);
  set glassDispersion(double v) => _put('glassDispersion', v);
  double get glassSpecular => _d('glassSpecular', .75);
  set glassSpecular(double v) => _put('glassSpecular', v);
  double get glassLightAngle => _d('glassLightAngle', .8);
  set glassLightAngle(double v) => _put('glassLightAngle', v);
  double get glassBlur => _d('glassBlur', 5);
  set glassBlur(double v) => _put('glassBlur', v);
  double get glassTint => _d('glassTint', .10);
  set glassTint(double v) => _put('glassTint', v);
  int get glassTintColor => _n('glassTintColor', 0xFFFFFFFF);
  set glassTintColor(int v) => _put('glassTintColor', v);
  double get glassSaturation => _d('glassSaturation', 1.25);
  set glassSaturation(double v) => _put('glassSaturation', v);
  double get glassFlow => _d('glassFlow', 0);
  set glassFlow(double v) => _put('glassFlow', v);
  double get glassCurve => _d('glassCurve', .6);
  set glassCurve(double v) => _put('glassCurve', v);
  double get glassShade => _d('glassShade', .5);
  set glassShade(double v) => _put('glassShade', v);
  double get glassMagnify => _d('glassMagnify', .3);
  set glassMagnify(double v) => _put('glassMagnify', v);
  bool get glassTouchLens => _b('glassTouchLens', true);
  set glassTouchLens(bool v) => _put('glassTouchLens', v);

  void applyGlassPreset(String name) {
    switch (name) {
      case 'clear':
        _m.addAll({'glassRefraction': .8, 'glassBezel': 22.0, 'glassDispersion': .5, 'glassSpecular': .9, 'glassBlur': 1.5, 'glassTint': .03, 'glassSaturation': 1.15, 'glassFlow': 0.0});
        break;
      case 'frosted':
        _m.addAll({'glassRefraction': .35, 'glassBezel': 14.0, 'glassDispersion': .1, 'glassSpecular': .5, 'glassBlur': 12.0, 'glassTint': .16, 'glassSaturation': 1.3, 'glassFlow': 0.0});
        break;
      case 'crystal':
        _m.addAll({'glassRefraction': 1.0, 'glassBezel': 26.0, 'glassDispersion': .85, 'glassSpecular': 1.1, 'glassBlur': 2.5, 'glassTint': .05, 'glassSaturation': 1.4, 'glassFlow': .2});
        break;
      case 'smoky':
        _m.addAll({'glassRefraction': .5, 'glassBezel': 16.0, 'glassDispersion': .2, 'glassSpecular': .55, 'glassBlur': 8.0, 'glassTint': .42, 'glassTintColor': 0xFF101218, 'glassSaturation': 1.0, 'glassFlow': 0.0});
        break;
      default: // ios26
        _m.addAll({'glassRefraction': .6, 'glassBezel': 18.0, 'glassDispersion': .35, 'glassSpecular': .75, 'glassBlur': 5.0, 'glassTint': .10, 'glassTintColor': 0xFFFFFFFF, 'glassSaturation': 1.25, 'glassFlow': 0.0});
    }
    notifyListeners();
    _schedule();
  }

  // ───────────── Theme ─────────────
  ExclipseThemeMode get theme => _e(ExclipseThemeMode.values, 'theme', ExclipseThemeMode.eclipse);
  set theme(ExclipseThemeMode v) => _put('theme', v.name);
  int get accent => _n('accent', 0xFF8FA8FF);
  set accent(int v) => _put('accent', v);
  AnimationIntensity get motion => _e(AnimationIntensity.values, 'motion', AnimationIntensity.full);
  set motion(AnimationIntensity v) => _put('motion', v.name);
  bool get haptics => _b('haptics', true);
  set haptics(bool v) => _put('haptics', v);

  // ───────────── Home ─────────────
  int get columns => _n('columns', 4);
  set columns(int v) => _put('columns', v);
  int get rows => _n('rows', 6);
  set rows(int v) => _put('rows', v);
  int get dockSlots => _n('dockSlots', 4);
  set dockSlots(int v) => _put('dockSlots', v);
  double get iconScale => _d('iconScale', 1.0);
  set iconScale(double v) => _put('iconScale', v);
  IconShape get iconShape => _e(IconShape.values, 'iconShape', IconShape.squircle);
  set iconShape(IconShape v) => _put('iconShape', v.name);
  bool get showLabels => _b('showLabels', true);
  set showLabels(bool v) => _put('showLabels', v);
  bool get dockGlass => _b('dockGlass', true);
  set dockGlass(bool v) => _put('dockGlass', v);
  bool get addNewApps => _b('addNewApps', true);
  set addNewApps(bool v) => _put('addNewApps', v);
  bool get lockLayout => _b('lockLayout', false);
  set lockLayout(bool v) => _put('lockLayout', v);

  // ───────────── Animations ─────────────
  AppOpenStyle get openStyle => _e(AppOpenStyle.values, 'openStyle', AppOpenStyle.zoom);
  set openStyle(AppOpenStyle v) => _put('openStyle', v.name);
  double get openSpeed => _d('openSpeed', 1.0);
  set openSpeed(double v) => _put('openSpeed', v);
  double get openBounce => _d('openBounce', .35);
  set openBounce(double v) => _put('openBounce', v);
  double get openCorner => _d('openCorner', 34);
  set openCorner(double v) => _put('openCorner', v);
  bool get closeAnimation => _b('closeAnimation', true);
  set closeAnimation(bool v) => _put('closeAnimation', v);
  bool get iconJiggle => _b('iconJiggle', true);
  set iconJiggle(bool v) => _put('iconJiggle', v);
  bool get depthBlur => _b('depthBlur', true);
  set depthBlur(bool v) => _put('depthBlur', v);

  // ───────────── Wallpaper ─────────────
  WallpaperKind get wallpaper => _e(WallpaperKind.values, 'wallpaper', WallpaperKind.eclipse);
  set wallpaper(WallpaperKind v) => _put('wallpaper', v.name);
  String? get wallpaperPath => _s('wallpaperPath');
  set wallpaperPath(String? v) => _put('wallpaperPath', v);
  double get wallpaperDim => _d('wallpaperDim', .12);
  set wallpaperDim(double v) => _put('wallpaperDim', v);
  bool get parallax => _b('parallax', true);
  set parallax(bool v) => _put('parallax', v);
  bool get animatedWallpaper => _b('animatedWallpaper', false);
  set animatedWallpaper(bool v) => _put('animatedWallpaper', v);

  // ───────────── Islands ─────────────
  IslandStyle get island => _e(IslandStyle.values, 'island', IslandStyle.dynamicIsland);
  set island(IslandStyle v) => _put('island', v.name);
  double get islandOffsetY => _d('islandOffsetY', 0);
  set islandOffsetY(double v) => _put('islandOffsetY', v);
  double get islandOffsetX => _d('islandOffsetX', 0);
  set islandOffsetX(double v) => _put('islandOffsetX', v);
  double get islandScale => _d('islandScale', 1);
  set islandScale(double v) => _put('islandScale', v);
  double get islandClosedScale => _d('islandClosedScale', 1.0);
  set islandClosedScale(double v) => _put('islandClosedScale', v);
  double get islandOpenScale => _d('islandOpenScale', 1.0);
  set islandOpenScale(double v) => _put('islandOpenScale', v);
  bool get fnBrightness => _b('fnBrightness', true);
  set fnBrightness(bool v) => _put('fnBrightness', v);
  bool get fnVolume => _b('fnVolume', true);
  set fnVolume(bool v) => _put('fnVolume', v);
  bool get fnTorch => _b('fnTorch', true);
  set fnTorch(bool v) => _put('fnTorch', v);
  bool get fnRecorder => _b('fnRecorder', true);
  set fnRecorder(bool v) => _put('fnRecorder', v);
  bool get fnStopwatch => _b('fnStopwatch', true);
  set fnStopwatch(bool v) => _put('fnStopwatch', v);
  bool get islandIdle => _b('islandIdle', false);
  set islandIdle(bool v) => _put('islandIdle', v);
  bool get islandGlass => _b('islandGlass', false);
  set islandGlass(bool v) => _put('islandGlass', v);
  bool get islandHideContent => _b('islandHideContent', false);
  set islandHideContent(bool v) => _put('islandHideContent', v);
  bool get islandMedia => _b('islandMedia', true);
  set islandMedia(bool v) => _put('islandMedia', v);
  bool get islandCharging => _b('islandCharging', true);
  set islandCharging(bool v) => _put('islandCharging', v);
  double get islandAlertSeconds => _d('islandAlertSeconds', 4.5);
  set islandAlertSeconds(double v) => _put('islandAlertSeconds', v);
  PeelSide get peelSide => _e(PeelSide.values, 'peelSide', PeelSide.right);
  set peelSide(PeelSide v) => _put('peelSide', v.name);
  double get cutoutSize => _d('cutoutSize', 16);
  set cutoutSize(double v) => _put('cutoutSize', v);

  // ───────────── Gestures ─────────────
  bool get gSearch => _b('gSearch', true);
  set gSearch(bool v) => _put('gSearch', v);
  List<String> get ccTiles {
    final v = _s('ccTiles');
    if (v == null) return List<String>.of(kCcDefaultTiles);
    return v.isEmpty ? <String>[] : v.split(',');
  }

  set ccTiles(List<String> v) => _put('ccTiles', v.join(','));
  int get ccAccent => _n('ccAccent', 0xFF0A84FF);
  set ccAccent(int v) => _put('ccAccent', v);
  double get ccRadius => _d('ccRadius', 28.0);
  set ccRadius(double v) => _put('ccRadius', v);
  double get ccScale => _d('ccScale', 1.0);
  set ccScale(double v) => _put('ccScale', v);
  double get ccDim => _d('ccDim', .5);
  set ccDim(double v) => _put('ccDim', v);
  bool get ccApple => _b('ccApple', true);
  set ccApple(bool v) => _put('ccApple', v);
  int get ccStyle => _n('ccStyle', 0);
  set ccStyle(int v) => _put('ccStyle', v);
  bool get gControl => _b('gControl', true);
  set gControl(bool v) => _put('gControl', v);
  bool get gNotif => _b('gNotif', true);
  set gNotif(bool v) => _put('gNotif', v);
  bool get gDrawer => _b('gDrawer', true);
  set gDrawer(bool v) => _put('gDrawer', v);

  // ───────────── Usage ─────────────
  Map<String, int> get usage {
    final v = _m['usage'];
    if (v is Map) return v.map((k, e) => MapEntry(k.toString(), (e as num).toInt()));
    return <String, int>{};
  }

  void bumpUsage(String pkg) {
    final u = usage;
    u[pkg] = (u[pkg] ?? 0) + 1;
    _m['usage'] = u;
    _schedule();
  }


  // ───────────── Island animation ─────────────
  double get islandSpeed => _d('islandSpeed', 1.0);
  set islandSpeed(double v) => _put('islandSpeed', v);
  double get islandBounce => _d('islandBounce', .5);
  set islandBounce(double v) => _put('islandBounce', v);
  double get islandLiquid => _d('islandLiquid', 1.0);
  set islandLiquid(double v) => _put('islandLiquid', v);

  // ───────────── Lock screen ─────────────
  bool get lockOnScreenOff => _b('lockOnScreenOff', true);
  set lockOnScreenOff(bool v) => _put('lockOnScreenOff', v);
  bool get lockEnabled => _b('lockEnabled', false);
  set lockEnabled(bool v) => _put('lockEnabled', v);
  LockClockStyle get lockClock => _e(LockClockStyle.values, 'lockClock', LockClockStyle.glass);
  set lockClock(LockClockStyle v) => _put('lockClock', v.name);
  double get lockClockX => _d('lockClockX', 0.0);
  set lockClockX(double v) => _put('lockClockX', v);
  double get lockClockY => _d('lockClockY', -1.0);
  set lockClockY(double v) => _put('lockClockY', v);
  double get lockDateX => _d('lockDateX', 0.0);
  set lockDateX(double v) => _put('lockDateX', v);
  double get lockDateY => _d('lockDateY', -1.0);
  set lockDateY(double v) => _put('lockDateY', v);
  double get lockDateSize => _d('lockDateSize', 17.0);
  set lockDateSize(double v) => _put('lockDateSize', v);
  int get lockDateColor => _n('lockDateColor', 0xFFFFFFFF);
  set lockDateColor(int v) => _put('lockDateColor', v);
  String get lockFont => _s('lockFont') ?? 'sans-serif';
  set lockFont(String v) => _put('lockFont', v);
  double get lockClockW => _d('lockClockW', 1.0);
  set lockClockW(double v) => _put('lockClockW', v);
  double get lockNotifW => _d('lockNotifW', 1.0);
  set lockNotifW(double v) => _put('lockNotifW', v);
  int get lockHoldMs => _n('lockHoldMs', 600);
  set lockHoldMs(int v) => _put('lockHoldMs', v);
  double get lockUiScale => _d('lockUiScale', .8);
  set lockUiScale(double v) => _put('lockUiScale', v);
  double get lockNotifY => _d('lockNotifY', -1.0);
  set lockNotifY(double v) => _put('lockNotifY', v);
  double get lockNotifScale => _d('lockNotifScale', .82);
  set lockNotifScale(double v) => _put('lockNotifScale', v);
  double get lockClockSize => _d('lockClockSize', .75);
  set lockClockSize(double v) => _put('lockClockSize', v);
  int get lockClockColor => _n('lockClockColor', 0xFF5EC8FF);
  set lockClockColor(int v) => _put('lockClockColor', v);
  bool get lockGlass => _b('lockGlass', true);
  set lockGlass(bool v) => _put('lockGlass', v);
  bool get lockShowDate => _b('lockShowDate', true);
  set lockShowDate(bool v) => _put('lockShowDate', v);
  bool get lockNotifs => _b('lockNotifs', true);
  set lockNotifs(bool v) => _put('lockNotifs', v);
  bool get lockShortcuts => _b('lockShortcuts', true);
  set lockShortcuts(bool v) => _put('lockShortcuts', v);
  bool get lockFingerprint => _b('lockFingerprint', true);
  set lockFingerprint(bool v) => _put('lockFingerprint', v);
  bool get lockSwipe => _b('lockSwipe', true);
  set lockSwipe(bool v) => _put('lockSwipe', v);
  UnlockAnim get lockAnim => _e(UnlockAnim.values, 'lockAnim', UnlockAnim.ripple);
  set lockAnim(UnlockAnim v) => _put('lockAnim', v.name);
  ScanEffect get lockScan => _e(ScanEffect.values, 'lockScan', ScanEffect.flames);
  set lockScan(ScanEffect v) => _put('lockScan', v.name);
  bool get lockWidgetsAuto => _b('lockWidgetsAuto', true);
  set lockWidgetsAuto(bool v) => _put('lockWidgetsAuto', v);
  double get lockWidgetsY => _d('lockWidgetsY', .62);
  set lockWidgetsY(double v) => _put('lockWidgetsY', v);
  double get lockWidgetsH => _d('lockWidgetsH', 90.0);
  set lockWidgetsH(double v) => _put('lockWidgetsH', v);
  double get lockWidgetsGap => _d('lockWidgetsGap', 8.0);
  set lockWidgetsGap(double v) => _put('lockWidgetsGap', v);
  List<String> get lockWidgets {
    final v = _s('lockWidgets');
    if (v == null) return <String>['battery', 'date'];
    return v.isEmpty ? <String>[] : v.split(',');
  }

  set lockWidgets(List<String> v) => _put('lockWidgets', v.join(','));
  Map<String, dynamic> get lockWidgetCfg {
    final v = _m['lockWidgetCfg'];
    return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  }

  void setLockWidgetCfg(String kind, Map<String, dynamic> cfg) {
    final all = lockWidgetCfg;
    all[kind] = cfg;
    _put('lockWidgetCfg', all);
  }

  // ───────────── Derived helpers ─────────────
  double get motionScale {
    switch (motion) {
      case AnimationIntensity.full:
        return 1;
      case AnimationIntensity.balanced:
        return .75;
      case AnimationIntensity.minimal:
        return .45;
      case AnimationIntensity.off:
        return 0;
    }
  }

  bool get dark => theme != ExclipseThemeMode.solar && theme != ExclipseThemeMode.frost;
}
