import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import 'notification_hub.dart';

enum ActivityKind { notification, media, charging, progress, control }

@immutable
class IslandActivity {
  const IslandActivity({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.glyph,
    this.icon,
    this.art,
    this.progress = -1,
    this.playing = false,
    this.notification,
    this.appName = '',
  });

  final String id;
  final ActivityKind kind;
  final String title;
  final String subtitle;
  final String appName;
  final Color accent;
  final IconData glyph;
  final Uint8List? icon;
  final Uint8List? art;
  final double progress;
  final bool playing;
  final LiveNotification? notification;
}

/// Decides which (max two) activities the island shows and for how long:
///  - a fresh notification becomes the primary "alert" for [Prefs.islandAlertSeconds]
///    and then lingers as a compact activity for ~10s;
///  - a second activity appears as a detached bubble; with only one there is no bubble;
///  - media / progress notifications stay while they are alive.
class IslandController extends ChangeNotifier {
  IslandController._();
  static final IslandController i = IslandController._();

  final NotificationHub hub = NotificationHub.i;
  final Map<String, _Entry> _entries = <String, _Entry>{};
  String? alertId;
  String? _pinnedId;
  Timer? _alertTimer;
  StreamSubscription<LiveNotification>? _postSub;
  StreamSubscription<BatteryInfo>? _chargeSub;
  bool started = false;

  StreamSubscription<String>? _sysSub;

  void start() {
    _sysSub ??= Native.lifecycle.listen((e) {
      if (e.startsWith('ringer:')) {
        final m = int.tryParse(e.substring(7));
        if (m != null) showRinger(m);
      }
    });
    if (started) return;
    started = true;
    hub.addListener(_onHub);
    _postSub = hub.onPosted.listen(_onPosted);
    _chargeSub = hub.onChargeChange.listen((b) {
      if (!Prefs.i.islandCharging || !b.charging) return;
      _add(
        _Entry(
          IslandActivity(
            id: 'charging',
            kind: ActivityKind.charging,
            title: 'Charging',
            subtitle: '${b.level}%',
            accent: const Color(0xFF34C759),
            glyph: Icons.bolt_rounded,
            progress: b.level / 100,
          ),
          priority: 2,
          lifetime: const Duration(seconds: 6),
        ),
        announce: true,
      );
    });
  }

  /// Opens the control panel (brightness, volume, flashlight, stopwatch) as an activity.
  void showControls() {
    if (!(Prefs.i.fnBrightness || Prefs.i.fnVolume || Prefs.i.fnTorch || Prefs.i.fnStopwatch || Prefs.i.fnRecorder)) return;
    _showCard('ctl', 'Controls', Icons.tune_rounded, const Color(0xFFFFFFFF));
  }

  /// Brightness, volume and the flashlight each open as their own island card.
  void showBrightness() => _showCard('ctl_bright', 'Brightness', Icons.wb_sunny_rounded, const Color(0xFFFFD60A));
  void showVolume() => _showCard('ctl_vol', 'Volume', Icons.volume_up_rounded, const Color(0xFF0A84FF));
  void showTorch() => _showCard('ctl_torch', 'Flashlight', Icons.flashlight_on_rounded, const Color(0xFFFFD60A));

  /// Short-lived system events (ringer mode, etc). They are not notifications: they show for a moment
  /// and the island goes back to whatever it was showing.
  void flash(String id, String title, IconData glyph, Color accent, {int ms = 2400}) {
    Haptic.light();
    _add(
      _Entry(
        IslandActivity(id: id, kind: ActivityKind.control, title: title, subtitle: '', accent: accent, glyph: glyph),
        priority: 12,
        lifetime: Duration(milliseconds: ms),
      ),
      announce: true,
    );
    _pinnedId = id;
    notifyListeners();
  }

  void showRinger(int mode) {
    if (mode == 0) {
      flash('sys_ringer', 'Silent', Icons.notifications_off_rounded, const Color(0xFFFF453A));
    } else if (mode == 1) {
      flash('sys_ringer', 'Vibrate', Icons.vibration_rounded, const Color(0xFFFFD60A));
    } else {
      flash('sys_ringer', 'Ring', Icons.notifications_active_rounded, const Color(0xFF30D158));
    }
  }

  void _showCard(String id, String title, IconData glyph, Color accent) {
    for (final k in const <String>['ctl', 'ctl_bright', 'ctl_vol', 'ctl_torch']) {
      if (k != id && _entries.containsKey(k)) dismiss(k);
    }
    if (_entries.containsKey(id)) {
      dismiss(id);
      return;
    }
    Haptic.medium();
    _add(
      _Entry(
        IslandActivity(id: id, kind: ActivityKind.control, title: title, subtitle: '', accent: accent, glyph: glyph),
        priority: 9,
        lifetime: const Duration(seconds: 25),
      ),
      announce: false,
    );
    _pinnedId = id;
    notifyListeners();
  }

  void _onHub() {
    final m = hub.media;
    if (m == null || m.title.isEmpty || !Prefs.i.islandMedia) {
      final old = _entries.remove('media');
      old?.timer?.cancel();
      if (old != null) notifyListeners();
      return;
    }
    final existing = _entries['media'];
    if (existing == null && !m.playing) return; // do not surface paused media nobody started
    existing?.timer?.cancel();
    final act = IslandActivity(
      id: 'media',
      kind: ActivityKind.media,
      title: m.title,
      subtitle: m.artist,
      accent: const Color(0xFFFF5C7A),
      glyph: Icons.music_note_rounded,
      icon: hub.iconFor(m.packageName),
      art: m.artwork,
      progress: m.progress,
      playing: m.playing,
      appName: hub.appFor(m.packageName)?.name ?? 'Music',
    );
    final e = _Entry(act, priority: 1, created: existing?.created);
    if (!m.playing) {
      e.timer = Timer(const Duration(seconds: 25), () {
        _entries.remove('media');
        notifyListeners();
      });
    }
    _entries['media'] = e;
    notifyListeners();
  }

  void _onPosted(LiveNotification n) {
    if (Prefs.i.island == IslandStyle.off) return;
    final hide = Prefs.i.islandHideContent;
    final app = hub.appFor(n.packageName);
    final act = IslandActivity(
      id: 'n:${n.key}',
      kind: n.hasProgress ? ActivityKind.progress : ActivityKind.notification,
      title: hide ? (n.appName.isEmpty ? 'Notification' : n.appName) : (n.title.isEmpty ? n.appName : n.title),
      subtitle: hide ? 'New notification' : n.text,
      appName: n.appName,
      accent: app?.accent ?? hub.accentFor(n.packageName),
      glyph: Icons.notifications_rounded,
      icon: hub.iconFor(n.packageName),
      progress: n.progress,
      notification: n,
    );
    final sticky = n.hasProgress && n.progress < 1;
    _add(
      _Entry(act, priority: 3, lifetime: sticky ? null : const Duration(minutes: 30)),
      announce: !sticky || !_entries.containsKey(act.id),
    );
  }

  void _add(_Entry e, {required bool announce}) {
    _entries[e.activity.id]?.timer?.cancel();
    _entries[e.activity.id] = e;
    if (e.lifetime != null) {
      e.timer = Timer(e.lifetime!, () {
        _entries.remove(e.activity.id);
        if (alertId == e.activity.id) alertId = null;
        if (_pinnedId == e.activity.id) _pinnedId = null;
        notifyListeners();
      });
    }
    if (announce) {
      alertId = e.activity.id;
      _pinnedId = null;
      Haptic.light();
      _alertTimer?.cancel();
      _alertTimer = Timer(Duration(milliseconds: (Prefs.i.islandAlertSeconds * 1000).round()), () {
        alertId = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  /// Ordered activities: alert first, then pinned, then priority then newest.
  List<IslandActivity> get visible {
    final list = _entries.values.toList()
      ..sort((a, b) {
        int rank(_Entry e) {
          if (e.activity.id == alertId) return 3000;
          if (e.activity.id == _pinnedId) return 2000;
          return e.priority * 100;
        }

        final r = rank(b).compareTo(rank(a));
        if (r != 0) return r;
        return b.created.compareTo(a.created);
      });
    return list.take(4).map((e) => e.activity).toList();
  }

  IslandActivity? get primary {
    final v = visible;
    return v.isEmpty ? null : v.first;
  }

  IslandActivity? get secondary {
    final v = visible;
    return v.length < 2 ? null : v[1];
  }

  bool get alerting => alertId != null && primary?.id == alertId;

  void collapseAlert() {
    if (alertId == null) return;
    _alertTimer?.cancel();
    alertId = null;
    notifyListeners();
  }

  /// Flip to the next/previous activity in a stable order (used by the expanded card).
  void cycle(int dir) {
    final base = _entries.values.toList()
      ..sort((a, b) {
        final r = b.priority.compareTo(a.priority);
        return r != 0 ? r : b.created.compareTo(a.created);
      });
    if (base.length < 2) return;
    final cur = primary?.id;
    var idx = base.indexWhere((e) => e.activity.id == cur);
    if (idx < 0) idx = 0;
    final next = base[(idx + dir) % base.length < 0 ? 0 : (idx + dir) % base.length];
    _pinnedId = next.activity.id;
    alertId = null;
    Haptic.tap();
    notifyListeners();
  }

  /// Tapping the bubble brings it to the front (like iOS).
  void swapToSecondary() {
    final s = secondary;
    if (s == null) return;
    _pinnedId = s.id;
    alertId = null;
    Haptic.tap();
    notifyListeners();
  }

  /// Open the app behind a notification and drop it from the island.
  void openNotification(dynamic n) {
    if (n is LiveNotification) hub.open(n);
  }

  void dismiss(String id) {
    final e = _entries.remove(id);
    e?.timer?.cancel();
    if (alertId == id) alertId = null;
    if (_pinnedId == id) _pinnedId = null;
    notifyListeners();
  }

  void clearAll() {
    for (final e in _entries.values) {
      e.timer?.cancel();
    }
    _entries.clear();
    alertId = null;
    _pinnedId = null;
    notifyListeners();
  }

  /// Demo for Settings: fires one or two notifications so you can see the islands.
  Future<void> demo({int count = 1}) async {
    final apps = hub.sampleApps(2);
    final samples = <List<String>>[
      <String>['Messages', 'Ada', 'Are we still on for tonight? I booked the table 🍜'],
      <String>['Mail', 'Weekly digest', '12 new items waiting for you in your inbox'],
      <String>['Calendar', 'Design review', 'Starts in 10 minutes · Room 4'],
    ];
    for (var k = 0; k < count; k++) {
      final s = samples[k % samples.length];
      final app = k < apps.length ? apps[k] : null;
      hub.inject(LiveNotification(
        key: 'demo_${DateTime.now().microsecondsSinceEpoch}_$k',
        packageName: app?.packageName ?? 'demo.$k',
        appName: app?.name ?? s[0],
        title: s[1],
        text: s[2],
        when: DateTime.now(),
        simulated: true,
      ));
      if (k < count - 1) await Future<void>.delayed(const Duration(milliseconds: 1700));
    }
  }

}

class _Entry {
  _Entry(this.activity, {required this.priority, this.lifetime, DateTime? created}) : created = created ?? DateTime.now();
  final IslandActivity activity;
  final int priority;
  final Duration? lifetime;
  final DateTime created;
  Timer? timer;
}
