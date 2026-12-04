import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// An installed, launchable app.
@immutable
class LauncherApp {
  const LauncherApp({required this.packageName, required this.name, this.icon});
  final String packageName;
  final String name;
  final Uint8List? icon;

  /// Stable pseudo-random accent derived from the package name (used by islands).
  Color get accent {
    var h = 0;
    for (final c in packageName.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return HSVColor.fromAHSV(1, (h % 360).toDouble(), .55, 1).toColor();
  }
}

class MediaState {
  const MediaState({
    required this.packageName,
    required this.title,
    required this.artist,
    required this.playing,
    this.durationMs = 0,
    this.positionMs = 0,
    this.artwork,
    this.trackKey = '',
  });

  final String packageName;
  final String title;
  final String artist;
  final bool playing;
  final int durationMs;
  final int positionMs;
  final Uint8List? artwork;
  final String trackKey;

  double get progress => durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0).toDouble();

  static MediaState? fromMap(Map<dynamic, dynamic> map, MediaState? previous) {
    if (map['none'] == true) return null;
    final key = map['trackKey']?.toString() ?? '';
    final art = map['artwork'];
    Uint8List? artwork;
    if (art is Uint8List) {
      artwork = art;
    } else if (previous != null && previous.trackKey == key) {
      artwork = previous.artwork;
    }
    return MediaState(
      packageName: map['packageName']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      artist: map['artist']?.toString() ?? '',
      playing: map['playing'] == true,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      artwork: artwork,
      trackKey: key,
    );
  }
}

class BatteryInfo {
  const BatteryInfo({required this.level, required this.charging, required this.plugged});
  final int level;
  final bool charging;
  final bool plugged;
  static BatteryInfo? fromMap(dynamic m) {
    if (m is! Map) return null;
    return BatteryInfo(
      level: (m['level'] as num?)?.toInt() ?? 0,
      charging: m['charging'] == true,
      plugged: m['plugged'] == true,
    );
  }
}

/// Every native call in one place. Each call is defensive: if the native side
/// is unavailable (tests, desktop), it returns a harmless default.
class Native {
  static const _system = MethodChannel('exclipseos/system');
  static const _apps = MethodChannel('exclipseos/apps');
  static const _packages = EventChannel('exclipseos/packages');
  static const _lifecycle = EventChannel('exclipseos/lifecycle');
  static const _media = MethodChannel('exclipseos/media');
  static const _mediaEvents = EventChannel('exclipseos/media/events');
  static const _notif = MethodChannel('exclipseos/notifications');
  static const _notifEvents = EventChannel('exclipseos/notifications/events');
  static const _batteryQuery = MethodChannel('exclipseos/battery/query');
  static const _batteryEvents = EventChannel('exclipseos/battery');

  static Future<T?> _call<T>(MethodChannel c, String m, [Object? args]) async {
    try {
      return await c.invokeMethod<T>(m, args);
    } catch (_) {
      return null;
    }
  }

  // ── apps ──
  static Future<List<LauncherApp>> listApps() async {
    try {
      final raw = await _apps.invokeMethod<List<dynamic>>('list', {'iconSize': 160});
      final out = <LauncherApp>[];
      for (final e in raw ?? const <dynamic>[]) {
        final m = Map<dynamic, dynamic>.from(e as Map);
        out.add(LauncherApp(
          packageName: m['package'].toString(),
          name: m['name'].toString(),
          icon: m['icon'] is Uint8List ? m['icon'] as Uint8List : null,
        ));
      }
      out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return out;
    } catch (_) {
      return const <LauncherApp>[];
    }
  }

  /// [anim]: none | scale | reveal | system. [from] is in logical pixels.
  static Future<bool> launch(String pkg, {String anim = 'system', Rect? from, double dpr = 1}) async {
    final r = from ?? Rect.zero;
    final ok = await _call<bool>(_apps, 'launch', {
      'package': pkg,
      'anim': anim,
      'left': (r.left * dpr).round(),
      'top': (r.top * dpr).round(),
      'width': (r.width * dpr).round(),
      'height': (r.height * dpr).round(),
    });
    return ok ?? false;
  }

  static Future<void> appInfo(String pkg) => _call<void>(_apps, 'appInfo', {'package': pkg});
  static Future<void> uninstall(String pkg) => _call<void>(_apps, 'uninstall', {'package': pkg});

  static Stream<String> get packageChanges {
    try {
      return _packages.receiveBroadcastStream().map((e) => e.toString()).handleError((_) {});
    } catch (_) {
      return const Stream<String>.empty();
    }
  }

  static Stream<String>? _lifeShared;
  static Stream<String> get lifecycle {
    try {
      // one shared platform subscription: the native side only supports a single listener
      return _lifeShared ??= _lifecycle.receiveBroadcastStream().map((e) => e.toString()).handleError((_) {}).asBroadcastStream();
    } catch (_) {
      return const Stream<String>.empty();
    }
  }

  // ── system ──
  static Future<bool> isDefaultHome() async => (await _call<bool>(_system, 'isDefaultHome')) ?? false;
  static Future<void> openHomeSettings() => _call<void>(_system, 'openHomeSettings');
  static Future<bool> notificationAccess() async => (await _call<bool>(_system, 'notificationAccess')) ?? false;
  static Future<void> openNotificationAccess() => _call<void>(_system, 'openNotificationAccess');
  static Future<void> openPanel(String name) => _call<void>(_system, 'openPanel', {'name': name});
  static Future<void> openUrl(String url) => _call<void>(_system, 'openUrl', {'url': url});
  static Future<bool> setTorch(bool on) async => (await _call<bool>(_system, 'setTorch', {'on': on})) ?? false;
  static Future<double> getVolume() async => (await _call<double>(_system, 'getVolume')) ?? .5;
  static Future<void> setVolume(double v) => _call<void>(_system, 'setVolume', {'value': v});
  static Future<double> getBrightness() async => (await _call<double>(_system, 'getBrightness')) ?? .6;
  static Future<int> torchMax() async => (await _call<int>(_system, 'torchMax')) ?? 1;
  static Future<bool> setTorchLevel(int level) async => (await _call<bool>(_system, 'setTorch', {'on': level > 0, 'level': level})) ?? false;
  static Future<String> recStart() async => (await _call<String>(_system, 'recStart')) ?? 'error';
  static Future<String?> recStop() => _call<String>(_system, 'recStop');
  static Future<void> setBrightness(double v) => _call<void>(_system, 'setBrightness', {'value': v});
  static Future<Uint8List?> systemWallpaper() => _call<Uint8List>(_system, 'systemWallpaper');
  static Future<String?> pickImage() => _call<String>(_system, 'pickImage');
  static Future<String?> pickMedia({bool video = false}) => _call<String>(_system, 'pickMedia', {'kind': video ? 'video' : 'image'});

  // ── battery ──
  static Future<BatteryInfo?> battery() async => BatteryInfo.fromMap(await _call<dynamic>(_batteryQuery, 'get'));
  static Stream<BatteryInfo> get batteryStream {
    try {
      return _batteryEvents
          .receiveBroadcastStream()
          .map((e) => BatteryInfo.fromMap(e))
          .where((e) => e != null)
          .cast<BatteryInfo>()
          .handleError((_) {});
    } catch (_) {
      return const Stream<BatteryInfo>.empty();
    }
  }

  // ── media ──
  static Future<void> playPause() => _call<void>(_media, 'playPause');
  static Future<void> next() => _call<void>(_media, 'next');
  static Future<void> previous() => _call<void>(_media, 'previous');
  static Future<void> seek(int ms) => _call<void>(_media, 'seek', {'positionMs': ms});
  static Future<void> refreshMedia() => _call<void>(_media, 'refresh');
  static Stream<Map<dynamic, dynamic>> get mediaEvents {
    try {
      return _mediaEvents
          .receiveBroadcastStream()
          .where((e) => e is Map)
          .map((e) => Map<dynamic, dynamic>.from(e as Map))
          .handleError((_) {});
    } catch (_) {
      return const Stream<Map<dynamic, dynamic>>.empty();
    }
  }

  // ── notifications ──
  static Stream<Map<dynamic, dynamic>> get notificationEvents {
    try {
      return _notifEvents
          .receiveBroadcastStream()
          .where((e) => e is Map)
          .map((e) => Map<dynamic, dynamic>.from(e as Map))
          .handleError((_) {});
    } catch (_) {
      return const Stream<Map<dynamic, dynamic>>.empty();
    }
  }

  static Future<List<Map<dynamic, dynamic>>> activeNotifications() async {
    final raw = await _call<List<dynamic>>(_notif, 'active');
    return (raw ?? const <dynamic>[]).whereType<Map>().map((e) => Map<dynamic, dynamic>.from(e)).toList();
  }

  static Future<void> dismissNotification(String key) => _call<void>(_notif, 'dismiss', {'key': key});
  static Future<void> dismissAllNotifications() => _call<void>(_notif, 'dismissAll');
  static Future<bool> openNotification(String key) async =>
      (await _call<bool>(_notif, 'open', {'key': key})) ?? false;
}
