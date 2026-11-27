import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/native.dart';

/// One notification, either real (from the listener service) or injected for testing.
@immutable
class LiveNotification {
  const LiveNotification({
    required this.key,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.text,
    required this.when,
    this.progress = -1,
    this.ongoing = false,
    this.category = '',
    this.simulated = false,
  });

  final String key;
  final String packageName;
  final String appName;
  final String title;
  final String text;
  final DateTime when;
  final double progress; // 0..1, or <0 for none
  final bool ongoing;
  final String category;
  final bool simulated;

  bool get hasProgress => progress >= 0;

  static LiveNotification fromMap(Map<dynamic, dynamic> m) => LiveNotification(
        key: m['key']?.toString() ?? '',
        packageName: m['packageName']?.toString() ?? '',
        appName: m['appName']?.toString() ?? '',
        title: m['title']?.toString() ?? '',
        text: m['text']?.toString() ?? '',
        when: DateTime.fromMillisecondsSinceEpoch((m['when'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
        progress: (m['progress'] as num?)?.toDouble() ?? -1,
        ongoing: m['ongoing'] == true,
        category: m['category']?.toString() ?? '',
      );
}

/// Central notification + media + battery feed used by every island and the
/// notification center.
class NotificationHub extends ChangeNotifier {
  NotificationHub._();
  static final NotificationHub i = NotificationHub._();

  final List<LiveNotification> _items = <LiveNotification>[];
  final StreamController<LiveNotification> _posted = StreamController<LiveNotification>.broadcast();
  StreamSubscription<Map<dynamic, dynamic>>? _notifSub;
  StreamSubscription<Map<dynamic, dynamic>>? _mediaSub;
  StreamSubscription<BatteryInfo>? _batterySub;
  bool started = false;

  MediaState? media;
  BatteryInfo? battery;
  bool _lastCharging = false;
  final StreamController<BatteryInfo> _chargeEvents = StreamController<BatteryInfo>.broadcast();

  List<LiveNotification> get items => List<LiveNotification>.unmodifiable(_items);
  Stream<LiveNotification> get onPosted => _posted.stream;
  Stream<BatteryInfo> get onChargeChange => _chargeEvents.stream;

  Map<String, LauncherApp> _appIndex = const <String, LauncherApp>{};
  void setApps(List<LauncherApp> apps) {
    _appIndex = <String, LauncherApp>{for (final a in apps) a.packageName: a};
  }

  LauncherApp? appFor(String pkg) => _appIndex[pkg];
  List<LauncherApp> get allApps => _appIndex.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  List<LauncherApp> sampleApps(int n) => _appIndex.values.where((a) => a.icon != null).take(n).toList();
  Uint8List? iconFor(String pkg) => _appIndex[pkg]?.icon;
  Color accentFor(String pkg) => _appIndex[pkg]?.accent ?? const Color(0xFF8FA8FF);

  Future<void> start() async {
    if (started) return;
    started = true;
    _notifSub = Native.notificationEvents.listen(_onNotifEvent);
    _mediaSub = Native.mediaEvents.listen((m) {
      media = MediaState.fromMap(m, media);
      notifyListeners();
    });
    battery = await Native.battery();
    _lastCharging = battery?.charging ?? false;
    _batterySub = Native.batteryStream.listen((b) {
      battery = b;
      if (b.charging != _lastCharging) {
        _lastCharging = b.charging;
        _chargeEvents.add(b);
      }
      notifyListeners();
    });
    await refresh();
  }

  /// Pull current active notifications (after Notification Access was granted).
  Future<void> refresh() async {
    final list = await Native.activeNotifications();
    for (final m in list) {
      _upsert(LiveNotification.fromMap(m), announce: false);
    }
    Native.refreshMedia();
    notifyListeners();
  }

  void _onNotifEvent(Map<dynamic, dynamic> m) {
    final type = m['type']?.toString();
    if (type == 'removed') {
      _items.removeWhere((n) => n.key == m['key']?.toString());
      notifyListeners();
    } else if (type == 'posted') {
      _upsert(LiveNotification.fromMap(m), announce: true);
      notifyListeners();
    }
  }

  void _upsert(LiveNotification n, {required bool announce}) {
    final idx = _items.indexWhere((e) => e.key == n.key);
    final isNew = idx < 0;
    if (!isNew) _items.removeAt(idx);
    _items.insert(0, n);
    if (_items.length > 60) _items.removeRange(60, _items.length);
    // announce new notifications, and progress updates only when they are new keys
    if (announce && (isNew || n.hasProgress)) _posted.add(n);
  }

  /// Test / demo injection (used by Settings > Islands).
  void inject(LiveNotification n) {
    _upsert(n, announce: true);
    notifyListeners();
  }

  void remove(String key) {
    _items.removeWhere((n) => n.key == key);
    notifyListeners();
    Native.dismissNotification(key);
  }

  void clear() {
    _items.clear();
    notifyListeners();
    Native.dismissAllNotifications();
  }

  Future<void> open(LiveNotification n) async {
    final ok = n.simulated ? false : await Native.openNotification(n.key);
    if (!ok) await Native.launch(n.packageName);
    if (!n.ongoing) remove(n.key);
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _mediaSub?.cancel();
    _batterySub?.cancel();
    super.dispose();
  }
}
