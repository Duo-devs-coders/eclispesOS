import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../core/haptics.dart';
import '../../core/native.dart';
import '../../glass/liquid_glass.dart';
import '../../islands/notification_hub.dart';
import '../../settings/settings_ui.dart';
import '../engine/home_engine.dart';
import '../models/home_item.dart';
import 'app_icon.dart';
import 'rect_util.dart';

typedef CfgSave = void Function(Map<String, dynamic>);

const List<String> _wd = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> _mo = <String>['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
String _2(int n) => n.toString().padLeft(2, '0');

/// Adaptive built-in widgets. Every one re-lays itself out from its real size.
class MoreWidgets {
  /// Set by the home shell so widgets can launch apps with the open animation.
  static void Function(LauncherApp app, Rect from)? launcher;

  static Widget? build(BuildContext context, HomeItem item, CfgSave save, bool preview, {VoidCallback? onSearch}) {
    final cfg = item.config ?? const <String, dynamic>{};
    switch (item.kind) {
      case 'clock':
        return _ClockW(cfg: cfg);
      case 'date':
        return _CalendarW(cfg: cfg);
      case 'battery':
        return const _BatteryW();
      case 'appfolder':
        return _AppFolderW(cfg: cfg, preview: preview);
      case 'photo':
        return _PhotoW(cfg: cfg, preview: preview, id: item.id);
      case 'video':
        return _VideoW(cfg: cfg, preview: preview, id: item.id);
      case 'todo':
        return _TodoW(cfg: cfg, save: save);
      case 'countdown':
        return _CountdownW(cfg: cfg);
      case 'yearprogress':
        return const _YearW();
      case 'pomodoro':
        return _PomodoroW(cfg: cfg);
      case 'toggles':
        return const _TogglesW();
      case 'notes':
        return _NotesW(cfg: cfg, save: save);
      case 'media':
        return const _MediaW();
      case 'search':
        return _SearchW(onSearch: onSearch, preview: preview);
    }
    return null;
  }
}

// ───────────────────────── ticking helper ─────────────────────────
class _Tick extends StatefulWidget {
  const _Tick({required this.builder, this.seconds = false});
  final Widget Function(DateTime now) builder;
  final bool seconds;
  @override
  State<_Tick> createState() => _TickState();
}

class _TickState extends State<_Tick> {
  Timer? _t;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _arm() {
    final n = DateTime.now();
    final wait = widget.seconds ? 1000 - n.millisecond : (60 - n.second) * 1000 - n.millisecond;
    _t = Timer(Duration(milliseconds: wait + 20), () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _arm();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_now);
}

Widget _ring(double size, double value, Color color, Widget? center, {double stroke = 6}) {
  return SizedBox(
    width: size,
    height: size,
    child: Stack(alignment: Alignment.center, children: <Widget>[
      SizedBox.expand(child: CircularProgressIndicator(value: value.clamp(0.0, 1.0).toDouble(), strokeWidth: stroke, strokeCap: StrokeCap.round, color: color, backgroundColor: Colors.white24)),
      if (center != null) center,
    ]),
  );
}

// ───────────────────────── clock ─────────────────────────
class _ClockW extends StatelessWidget {
  const _ClockW({required this.cfg});
  final Map<String, dynamic> cfg;

  @override
  Widget build(BuildContext context) {
    final analog = cfg['analog'] == true;
    final secs = cfg['seconds'] == true;
    final h24 = cfg['h24'] != false;
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      return _Tick(
        seconds: secs || analog,
        builder: (now) {
          if (analog) {
            return Padding(padding: const EdgeInsets.all(10), child: Center(child: AspectRatio(aspectRatio: 1, child: CustomPaint(painter: _Face(now, secs)))));
          }
          final hr = h24 ? now.hour : (now.hour % 12 == 0 ? 12 : now.hour % 12);
          final date = '${_wd[now.weekday - 1]}, ${now.day} ${_mo[now.month - 1].substring(0, 3)}';
          if (h < 70) {
            return Center(child: FittedBox(child: Padding(padding: const EdgeInsets.all(8), child: Text('${_2(hr)}:${_2(now.minute)}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w300)))));
          }
          if (w / h >= 1.7) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Row(children: <Widget>[
                Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${_2(hr)}:${_2(now.minute)}${secs ? ':${_2(now.second)}' : ''}', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w200, height: 1)))),
                if (w > 220) Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[Text(date, style: const TextStyle(color: Colors.white70, fontSize: 14)), Text(_mo[now.month - 1], style: const TextStyle(color: Colors.white54, fontSize: 12))]),
              ]),
            );
          }
          // square / tall: stacked hours over minutes
          final big = math.min(w, h * .42);
          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_2(hr), style: TextStyle(fontSize: big, fontWeight: FontWeight.w200, height: .95)))),
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_2(now.minute), style: TextStyle(fontSize: big, fontWeight: FontWeight.w200, height: .95, color: Colors.white.withAlpha(190))))),
              if (h > 150) Padding(padding: const EdgeInsets.only(top: 6), child: Text(date, style: const TextStyle(color: Colors.white70, fontSize: 13))),
            ]),
          );
        },
      );
    });
  }
}

class _Face extends CustomPainter {
  _Face(this.now, this.secs);
  final DateTime now;
  final bool secs;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    final tick = Paint()
      ..color = Colors.white54
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final o = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(c + o * (r * .86), c + o * (r * (i % 3 == 0 ? .74 : .8)), tick..strokeWidth = i % 3 == 0 ? 3 : 1.6);
    }
    void hand(double a, double len, double w, Color col) {
      canvas.drawLine(c, c + Offset(math.sin(a), -math.cos(a)) * (r * len), Paint()
        ..color = col
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round);
    }

    hand((now.hour % 12 + now.minute / 60) * math.pi / 6, .5, 5, Colors.white);
    hand((now.minute + now.second / 60) * math.pi / 30, .76, 3.5, Colors.white);
    if (secs) hand(now.second * math.pi / 30, .82, 1.8, const Color(0xFFFF9F0A));
    canvas.drawCircle(c, 4, Paint()..color = const Color(0xFFFF9F0A));
  }

  @override
  bool shouldRepaint(covariant _Face old) => old.now != now;
}

// ───────────────────────── calendar ─────────────────────────
class _CalendarW extends StatelessWidget {
  const _CalendarW({required this.cfg});
  final Map<String, dynamic> cfg;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      return _Tick(builder: (now) {
        if (h < 80 || w < 100) {
          return Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: <Widget>[Text('${now.day}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w300)), const SizedBox(width: 10), Text('${_wd[now.weekday - 1]}\n${_mo[now.month - 1].substring(0, 3)}', style: const TextStyle(color: Colors.white70, fontSize: 12))]));
        }
        if (h < 150 || w < 150) {
          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(_wd[now.weekday - 1].toUpperCase(), style: const TextStyle(color: Color(0xFFFF453A), fontWeight: FontWeight.w800, fontSize: 13)),
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text('${now.day}', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w300, height: 1)))),
              Text(_mo[now.month - 1], style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ]),
          );
        }
        // month grid
        final first = DateTime(now.year, now.month, 1);
        final days = DateUtils.getDaysInMonth(now.year, now.month);
        final lead = first.weekday - 1;
        final rows = ((lead + days) / 7).ceil();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(children: <Widget>[
            Row(children: <Widget>[Text(_mo[now.month - 1], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFFFF453A))), const Spacer(), Text('${now.year}', style: const TextStyle(color: Colors.white54, fontSize: 12))]),
            const SizedBox(height: 4),
            Row(children: <Widget>[for (final d in 'MTWTFSS'.split('')) Expanded(child: Center(child: Text(d, style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w700))))]),
            Expanded(
              child: Column(children: <Widget>[
                for (var r = 0; r < rows; r++)
                  Expanded(
                    child: Row(children: <Widget>[
                      for (var k = 0; k < 7; k++)
                        Expanded(
                          child: Builder(builder: (context) {
                            final d = r * 7 + k - lead + 1;
                            if (d < 1 || d > days) return const SizedBox.shrink();
                            final today = d == now.day;
                            return Center(
                              child: Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: today ? const BoxDecoration(color: Color(0xFFFF453A), shape: BoxShape.circle) : null,
                                child: Text('$d', style: TextStyle(fontSize: 11.5, fontWeight: today ? FontWeight.w800 : FontWeight.w500, color: k >= 5 && !today ? Colors.white54 : Colors.white)),
                              ),
                            );
                          }),
                        ),
                    ]),
                  ),
              ]),
            ),
          ]),
        );
      });
    });
  }
}

// ───────────────────────── battery ─────────────────────────
class _BatteryW extends StatelessWidget {
  const _BatteryW();
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      return ListenableBuilder(
        listenable: NotificationHub.i,
        builder: (context, _) {
          final b = NotificationHub.i.battery;
          final level = b?.level ?? 0;
          final chg = b?.charging == true;
          final col = chg ? const Color(0xFF34C759) : (level <= 20 ? const Color(0xFFFF453A) : Colors.white);
          final pct = b == null ? '—' : '$level%';
          final label = chg ? 'Charging' : (level <= 20 ? 'Low battery' : 'Battery');
          final icon = Icon(chg ? Icons.bolt_rounded : Icons.battery_std_rounded, color: col, size: 20);
          if (h < 80 && w < 110) return Center(child: _ring(math.min(w, h) - 18, level / 100, col, Text(pct, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)), stroke: 4));
          if (w / h >= 1.5) {
            final s = math.min(h - 20, 74.0);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: <Widget>[
                _ring(s, level / 100, col, icon),
                const SizedBox(width: 14),
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[FittedBox(fit: BoxFit.scaleDown, child: Text(pct, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600))), Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12.5))])),
              ]),
            );
          }
          final s = math.min(w - 36, h * .52);
          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              _ring(s, level / 100, col, Column(mainAxisSize: MainAxisSize.min, children: <Widget>[icon, Text(pct, style: TextStyle(fontSize: s * .26, fontWeight: FontWeight.w700))]), stroke: s > 90 ? 9 : 6),
              if (h > 130) ...<Widget>[const SizedBox(height: 8), Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13))],
              if (h > 190) ...<Widget>[
                const SizedBox(height: 10),
                Row(children: <Widget>[for (var i = 0; i < 10; i++) Expanded(child: Container(height: 8, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: i < (level / 10).ceil() ? col : Colors.white24, borderRadius: BorderRadius.circular(3))))]),
              ],
            ]),
          );
        },
      );
    });
  }
}

// ───────────────────────── app folder ─────────────────────────
class _AppFolderW extends StatelessWidget {
  const _AppFolderW({required this.cfg, required this.preview});
  final Map<String, dynamic> cfg;
  final bool preview;

  List<LauncherApp> _apps() {
    final pk = (cfg['pkgs'] as List?)?.map((e) => e.toString()).toList();
    if (pk == null) return NotificationHub.i.allApps.where((a) => a.icon != null).take(4).toList();
    return pk.map(NotificationHub.i.appFor).whereType<LauncherApp>().toList();
  }

  @override
  Widget build(BuildContext context) {
    final liquid = cfg['liquid'] == true;
    final apps = _apps();
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      const pad = 10.0, gap = 8.0;
      final cols = w < 120 ? 1 : (w < 190 ? 2 : (w < 270 ? 3 : 4));
      final rows = h < 120 ? 1 : (h < 190 ? 2 : (h < 270 ? 3 : 4));
      final ts = math.min((w - pad * 2 - gap * (cols - 1)) / cols, (h - pad * 2 - gap * (rows - 1)) / rows);
      final cap = cols * rows;
      return Padding(
        padding: const EdgeInsets.all(pad),
        child: Center(
          child: Wrap(spacing: gap, runSpacing: gap, alignment: WrapAlignment.center, children: <Widget>[
            for (var i = 0; i < math.min(cap, apps.length); i++) _FolderTile(app: apps[i], size: ts, liquid: liquid, preview: preview),
          ]),
        ),
      );
    });
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({required this.app, required this.size, required this.liquid, required this.preview});
  final LauncherApp app;
  final double size;
  final bool liquid;
  final bool preview;
  @override
  Widget build(BuildContext context) {
    final r = size * .34;
    final inner = Center(child: AppIcon(app: app, size: size * .62));
    return GestureDetector(
      onTap: preview ? null : () => MoreWidgets.launcher?.call(app, globalRectOf(context)),
      child: SizedBox(
        width: size,
        height: size,
        child: liquid
            ? LiquidGlass(radius: r, level: GlassLevel.card, interactive: true, child: inner)
            : DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(r),
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Colors.white.withAlpha(46), Colors.white.withAlpha(12)]),
                  border: Border.all(color: Colors.white.withAlpha(70), width: 1.2),
                  boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3))],
                ),
                child: inner,
              ),
      ),
    );
  }
}

// ───────────────────────── photo ─────────────────────────
class _PhotoW extends StatefulWidget {
  const _PhotoW({required this.cfg, required this.preview, required this.id});
  final Map<String, dynamic> cfg;
  final bool preview;
  final String id;
  @override
  State<_PhotoW> createState() => _PhotoWState();
}

class _PhotoWState extends State<_PhotoW> {
  int _i = 0;
  Timer? _t;

  List<String> get _paths => ((widget.cfg['paths'] as List?) ?? const <dynamic>[]).map((e) => e.toString()).toList();

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _arm() {
    _t?.cancel();
    final secs = ((widget.cfg['interval'] as num?) ?? 8).toInt().clamp(3, 120);
    if (_paths.length > 1 && !widget.preview) {
      _t = Timer.periodic(Duration(seconds: secs), (_) {
        if (mounted && TickerMode.of(context)) setState(() => _i = (_i + 1) % _paths.length);
      });
    }
  }

  @override
  void didUpdateWidget(covariant _PhotoW old) {
    super.didUpdateWidget(old);
    _arm();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paths = _paths;
    if (paths.isEmpty) {
      return GestureDetector(
        onTap: widget.preview ? null : () => showWidgetConfig(context, widget.id),
        child: const Center(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[Icon(Icons.add_photo_alternate_rounded, color: Colors.white70, size: 32), SizedBox(height: 6), Text('Add photos', style: TextStyle(color: Colors.white70, fontSize: 13))])),
      );
    }
    final p = paths[_i % paths.length];
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, c) {
      return GestureDetector(
        onTap: widget.preview ? null : () => setState(() => _i = (_i + 1) % paths.length),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 700),
          child: SizedBox.expand(
            key: ValueKey<String>(p),
            child: RepaintBoundary(
              child: Image.file(File(p), fit: widget.cfg['contain'] == true ? BoxFit.contain : BoxFit.cover, cacheWidth: (c.maxWidth * dpr).round().clamp(64, 1600), gaplessPlayback: true, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_rounded, color: Colors.white54))),
            ),
          ),
        ),
      );
    });
  }
}

// ───────────────────────── video ─────────────────────────
class _VideoW extends StatefulWidget {
  const _VideoW({required this.cfg, required this.preview, required this.id});
  final Map<String, dynamic> cfg;
  final bool preview;
  final String id;
  @override
  State<_VideoW> createState() => _VideoWState();
}

class _VideoWState extends State<_VideoW> with WidgetsBindingObserver {
  VideoPlayerController? _c;
  String? _path;
  bool _userPaused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  String? get _want => widget.cfg['path'] as String?;

  Future<void> _load() async {
    final path = _want;
    if (path == _path && _c != null) return;
    final old = _c;
    _c = null;
    _path = path;
    await old?.dispose();
    if (path == null || !File(path).existsSync()) {
      if (mounted) setState(() {});
      return;
    }
    final c = VideoPlayerController.file(File(path), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    try {
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(0);
      if (!mounted) {
        await c.dispose();
        return;
      }
      _c = c;
      if (!widget.preview) await c.play();
      setState(() {});
    } catch (_) {
      await c.dispose();
    }
  }

  @override
  void didUpdateWidget(covariant _VideoW old) {
    super.didUpdateWidget(old);
    if (old.cfg['path'] != widget.cfg['path']) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = _c;
    if (c == null) return;
    if (s == AppLifecycleState.resumed) {
      if (!_userPaused && !widget.preview) c.play();
    } else {
      c.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || !c.value.isInitialized) {
      return GestureDetector(
        onTap: widget.preview ? null : () => showWidgetConfig(context, widget.id),
        child: const Center(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[Icon(Icons.video_library_rounded, color: Colors.white70, size: 32), SizedBox(height: 6), Text('Add a video', style: TextStyle(color: Colors.white70, fontSize: 13))])),
      );
    }
    return GestureDetector(
      onTap: () {
        setState(() {
          _userPaused = c.value.isPlaying;
          _userPaused ? c.pause() : c.play();
        });
      },
      child: RepaintBoundary(
        child: ClipRect(
          child: FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c))),
        ),
      ),
    );
  }
}

// ───────────────────────── todo ─────────────────────────
class _TodoW extends StatelessWidget {
  const _TodoW({required this.cfg, required this.save});
  final Map<String, dynamic> cfg;
  final CfgSave save;

  List<Map<String, dynamic>> get _items => ((cfg['items'] as List?) ?? const <dynamic>[]).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  void _write(List<Map<String, dynamic>> l) => save(<String, dynamic>{...cfg, 'items': l});

  Future<void> _add(BuildContext context) async {
    final t = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New task'),
        content: TextField(controller: t, autofocus: true, decoration: const InputDecoration(hintText: 'What needs doing?'), onSubmitted: (v) => Navigator.pop(c, v)),
        actions: <Widget>[TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, t.text), child: const Text('Add'))],
      ),
    );
    if (r != null && r.trim().isNotEmpty) _write(<Map<String, dynamic>>[..._items, <String, dynamic>{'t': r.trim(), 'd': false}]);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return LayoutBuilder(builder: (context, c) {
      final rowH = 30.0;
      final room = ((c.maxHeight - 48) / rowH).floor().clamp(1, 12);
      final shown = items.take(room).toList();
      final done = items.where((e) => e['d'] == true).length;
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Row(children: <Widget>[
            const Icon(Icons.checklist_rounded, size: 16, color: Color(0xFF34C759)),
            const SizedBox(width: 6),
            Text(items.isEmpty ? 'To-do' : '$done/${items.length} done', style: TextStyle(color: Colors.white.withAlpha(180), fontSize: 12, fontWeight: FontWeight.w700)),
            const Spacer(),
            GestureDetector(onTap: () => _add(context), child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.add_circle_rounded, size: 22, color: Colors.white))),
          ]),
          const SizedBox(height: 2),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('Nothing to do. Tap +', style: TextStyle(color: Colors.white54, fontSize: 13)))
                : Column(children: <Widget>[
                    for (var i = 0; i < shown.length; i++)
                      SizedBox(
                        height: rowH,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            Haptic.tap();
                            final l = _items;
                            l[i]['d'] = !(l[i]['d'] == true);
                            _write(l);
                          },
                          onLongPress: () {
                            Haptic.medium();
                            final l = _items..removeAt(i);
                            _write(l);
                          },
                          child: Row(children: <Widget>[
                            Icon(shown[i]['d'] == true ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 19, color: shown[i]['d'] == true ? const Color(0xFF34C759) : Colors.white60),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${shown[i]['t']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, decoration: shown[i]['d'] == true ? TextDecoration.lineThrough : TextDecoration.none, color: shown[i]['d'] == true ? Colors.white38 : Colors.white))),
                          ]),
                        ),
                      ),
                  ]),
          ),
        ]),
      );
    });
  }
}

// ───────────────────────── shared adaptive ring card ─────────────────────────
class _RingCard extends StatelessWidget {
  const _RingCard({required this.value, required this.color, required this.center, required this.title, required this.big, required this.sub, this.action, this.onTap});
  final double value;
  final Color color;
  final Widget center;
  final String title;
  final String big;
  final String sub;
  final Widget? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      Widget body;
      if (w < 110 || h < 64) {
        body = Center(child: Padding(padding: const EdgeInsets.all(6), child: FittedBox(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[Text(big, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.1)), if (h >= 52) Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 11))]))));
      } else if (h >= w * .85 && h >= 110) {
        final s = math.min(w - 32, h * .5);
        body = Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
            _ring(s, value, color, center, stroke: s > 100 ? 9 : 6),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, child: Text(big, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
            Text(h > 170 ? '$title · $sub' : sub, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
            if (action != null) ...<Widget>[const SizedBox(height: 8), action!],
          ]),
        );
      } else {
        final s = math.min(h - 20, 76.0);
        body = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: <Widget>[
            _ring(s, value, color, center, stroke: 5),
            const SizedBox(width: 12),
            Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12.5)), FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(big, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600, height: 1.1))), Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 12))])),
            if (action != null) action!,
          ]),
        );
      }
      return onTap == null ? body : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: body);
    });
  }
}

// ───────────────────────── countdown ─────────────────────────
class _CountdownW extends StatelessWidget {
  const _CountdownW({required this.cfg});
  final Map<String, dynamic> cfg;
  @override
  Widget build(BuildContext context) {
    final ms = (cfg['date'] as num?)?.toInt();
    final title = (cfg['title'] as String?) ?? 'Countdown';
    return _Tick(builder: (now) {
      if (ms == null) return const Center(child: Padding(padding: EdgeInsets.all(8), child: Text('Tap in edit mode to set a date', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 13))));
      final left = DateTime.fromMillisecondsSinceEpoch(ms).difference(now);
      final past = left.isNegative;
      final d = left.abs();
      final days = d.inDays >= 1;
      final unit = days ? (d.inDays == 1 ? 'day' : 'days') : (d.inHours == 1 ? 'hour' : 'hours');
      final started = (cfg['start'] as num?)?.toInt() ?? ms - const Duration(days: 30).inMilliseconds;
      final prog = ((now.millisecondsSinceEpoch - started) / (ms - started)).clamp(0.0, 1.0).toDouble();
      return _RingCard(value: past ? 1 : prog, color: const Color(0xFFFF9F0A), center: const Icon(Icons.flag_rounded, size: 20, color: Color(0xFFFF9F0A)), title: title, big: days ? '${d.inDays}' : '${d.inHours}', sub: past ? '$unit ago' : '$unit left');
    });
  }
}

// ───────────────────────── year progress ─────────────────────────
class _YearW extends StatelessWidget {
  const _YearW();
  @override
  Widget build(BuildContext context) {
    return _Tick(builder: (now) {
      final start = DateTime(now.year, 1, 1);
      final end = DateTime(now.year + 1, 1, 1);
      final p = now.difference(start).inSeconds / end.difference(start).inSeconds;
      return _RingCard(value: p, color: const Color(0xFF5E9CFF), center: Text('${(p * 100).round()}%', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)), title: 'Year ${now.year}', big: '${(p * 100).toStringAsFixed(1)}%', sub: 'Day ${now.difference(start).inDays + 1}, ${end.difference(now).inDays} left');
    });
  }
}

// ───────────────────────── pomodoro ─────────────────────────
class _PomodoroW extends StatefulWidget {
  const _PomodoroW({required this.cfg});
  final Map<String, dynamic> cfg;
  @override
  State<_PomodoroW> createState() => _PomodoroWState();
}

class _PomodoroWState extends State<_PomodoroW> {
  Timer? _t;
  int _left = -1;
  bool _run = false;

  int get _total => (((widget.cfg['minutes'] as num?) ?? 25).toInt()) * 60;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _toggle() {
    Haptic.tap();
    if (_left < 0) _left = _total;
    if (_run) {
      _t?.cancel();
      setState(() => _run = false);
      return;
    }
    setState(() => _run = true);
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        _t?.cancel();
        Haptic.medium();
        setState(() {
          _run = false;
          _left = -1;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final left = _left < 0 ? _total : _left;
    return _RingCard(
      value: 1 - left / _total,
      color: const Color(0xFFFF6A5E),
      center: Icon(_run ? Icons.local_fire_department_rounded : Icons.timer_rounded, size: 20, color: const Color(0xFFFF6A5E)),
      title: 'Focus',
      big: '${_2(left ~/ 60)}:${_2(left % 60)}',
      sub: _run ? 'Stay with it' : (_left >= 0 ? 'Paused' : 'Tap to start'),
      onTap: _toggle,
      action: GestureDetector(onTap: _toggle, child: Container(width: 40, height: 40, decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle), child: Icon(_run ? Icons.pause_rounded : Icons.play_arrow_rounded))),
    );
  }
}

// ───────────────────────── quick toggles ─────────────────────────
class _TogglesW extends StatefulWidget {
  const _TogglesW();
  @override
  State<_TogglesW> createState() => _TogglesWState();
}

class _TogglesWState extends State<_TogglesW> {
  bool _torch = false;

  @override
  Widget build(BuildContext context) {
    final all = <(IconData, String, bool, VoidCallback)>[
      (Icons.flashlight_on_rounded, 'Torch', _torch, () async {
        final on = await Native.setTorch(!_torch);
        if (mounted) setState(() => _torch = on);
      }),
      (Icons.wifi_rounded, 'Internet', false, () => Native.openPanel('internet')),
      (Icons.bluetooth_rounded, 'Bluetooth', false, () => Native.openPanel('bluetooth')),
      (Icons.volume_up_rounded, 'Sound', false, () => Native.openPanel('sound')),
      (Icons.brightness_6_rounded, 'Display', false, () => Native.openPanel('display')),
      (Icons.do_not_disturb_on_rounded, 'Focus', false, () => Native.openPanel('dnd')),
      (Icons.flight_rounded, 'Airplane', false, () => Native.openPanel('airplane')),
      (Icons.location_on_rounded, 'Location', false, () => Native.openPanel('location')),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth < 120 ? 1 : (c.maxWidth < 200 ? 2 : (c.maxWidth < 300 ? 3 : 4));
      final rows = c.maxHeight < 100 ? 1 : (c.maxHeight < 190 ? 2 : 3);
      final n = math.min(all.length, cols * rows);
      final s = math.min((c.maxWidth - 20 - 8 * (cols - 1)) / cols, (c.maxHeight - 20 - 8 * (rows - 1)) / rows);
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Center(
          child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: <Widget>[
            for (var i = 0; i < n; i++)
              GestureDetector(
                onTap: () {
                  Haptic.tap();
                  all[i].$4();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: s,
                  height: s,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: all[i].$3 ? Colors.white : Colors.white.withAlpha(34), border: Border.all(color: Colors.white24, width: .8)),
                  child: Icon(all[i].$1, size: s * .46, color: all[i].$3 ? Colors.black87 : Colors.white),
                ),
              ),
          ]),
        ),
      );
    });
  }
}

// ───────────────────────── notes ─────────────────────────
class _NotesW extends StatelessWidget {
  const _NotesW({required this.cfg, required this.save});
  final Map<String, dynamic> cfg;
  final CfgSave save;

  Future<void> _edit(BuildContext context, String text) async {
    final c = TextEditingController(text: text);
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Quick note'),
        content: TextField(controller: c, maxLines: 8, autofocus: true, decoration: const InputDecoration(hintText: 'Type anything…')),
        actions: <Widget>[TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save'))],
      ),
    );
    if (r != null) save(<String, dynamic>{...cfg, 'text': r});
  }

  @override
  Widget build(BuildContext context) {
    final text = (cfg['text'] as String?) ?? '';
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final fs = (13 + (math.min(w, h) - 110) / 28).clamp(12.0, 20.0).toDouble();
      Widget body;
      if (h < 70) {
        body = Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(children: <Widget>[const Icon(Icons.sticky_note_2_rounded, size: 18, color: Color(0xFFFFD60A)), const SizedBox(width: 8), Expanded(child: Text(text.isEmpty ? 'Tap to write…' : text.replaceAll('\n', ' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: text.isEmpty ? Colors.white54 : Colors.white)))]));
      } else {
        body = Padding(
          padding: EdgeInsets.all(h > 130 ? 16 : 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Row(children: <Widget>[const Icon(Icons.sticky_note_2_rounded, size: 16, color: Color(0xFFFFD60A)), if (h >= 90) ...<Widget>[const SizedBox(width: 6), Text('Note', style: TextStyle(color: Colors.white.withAlpha(170), fontSize: 12, fontWeight: FontWeight.w700))], const Spacer(), if (h > 260 && text.isNotEmpty) Text('${text.length} chars', style: const TextStyle(color: Colors.white38, fontSize: 11))]),
            const SizedBox(height: 6),
            Expanded(child: Text(text.isEmpty ? 'Tap to write…' : text, overflow: TextOverflow.fade, style: TextStyle(fontSize: fs, height: 1.28, color: text.isEmpty ? Colors.white54 : Colors.white))),
          ]),
        );
      }
      return GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _edit(context, text), child: body);
    });
  }
}

// ───────────────────────── now playing ─────────────────────────
class _MediaW extends StatelessWidget {
  const _MediaW();

  Widget _art(MediaState? m, double s) => ClipRRect(
        borderRadius: BorderRadius.circular(math.max(8.0, s * .16)),
        child: SizedBox(
          width: s,
          height: s,
          child: m?.artwork != null
              ? Image.memory(m!.artwork!, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 320)
              : DecoratedBox(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Color(0xFF5B4BFF), Color(0xFF9B5BFF)])), child: Icon(Icons.music_note_rounded, color: Colors.white, size: s * .45)),
        ),
      );

  Widget _btn(IconData i, VoidCallback f, {double size = 30, bool filled = false}) => GestureDetector(
        onTap: () {
          Haptic.tap();
          f();
        },
        child: Container(padding: EdgeInsets.all(filled ? 8 : 4), decoration: filled ? const BoxDecoration(color: Colors.white24, shape: BoxShape.circle) : null, child: Icon(i, size: size, color: Colors.white)),
      );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      return ListenableBuilder(
        listenable: NotificationHub.i,
        builder: (context, _) {
          final m = NotificationHub.i.media;
          if (m == null) {
            return Center(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[const Icon(Icons.music_off_rounded, color: Colors.white54), if (h > 70) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Nothing playing', style: TextStyle(color: Colors.white54, fontSize: 13)))]));
          }
          final play = _btn(m.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, Native.playPause, size: 28, filled: true);
          if (h < 80 && w < 190) {
            return Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Row(children: <Widget>[play, const SizedBox(width: 8), Expanded(child: Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)))]));
          }
          if (w / h >= 1.7) {
            final s = h - 24;
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: <Widget>[
                _art(m, s),
                const SizedBox(width: 12),
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)), Text(m.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13))])),
                if (w > 260) _btn(Icons.skip_previous_rounded, Native.previous),
                play,
                if (w > 260) _btn(Icons.skip_next_rounded, Native.next),
              ]),
            );
          }
          final s = math.min(w - 28, h * .46);
          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              _art(m, s),
              const SizedBox(height: 10),
              Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(m.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              if (h > 200) ...<Widget>[const SizedBox(height: 8), ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: m.progress, minHeight: 4, color: Colors.white, backgroundColor: Colors.white24))],
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[_btn(Icons.skip_previous_rounded, Native.previous), const SizedBox(width: 10), play, const SizedBox(width: 10), _btn(Icons.skip_next_rounded, Native.next)]),
            ]),
          );
        },
      );
    });
  }
}

// ───────────────────────── search ─────────────────────────
class _SearchW extends StatelessWidget {
  const _SearchW({required this.onSearch, required this.preview});
  final VoidCallback? onSearch;
  final bool preview;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final tap = preview ? null : onSearch;
      if (w < 120 || h < 56) return GestureDetector(onTap: tap, behavior: HitTestBehavior.opaque, child: const Center(child: Icon(Icons.search_rounded, color: Colors.white, size: 26)));
      final bar = GestureDetector(
        onTap: tap,
        behavior: HitTestBehavior.opaque,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: SizedBox(height: math.min(h, 56.0), child: Row(children: <Widget>[const Icon(Icons.search_rounded, color: Colors.white70), const SizedBox(width: 10), Expanded(child: Text(w < 200 ? 'Search' : 'Search apps, web, math', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 16)))]))),
      );
      if (h < 110) return Center(child: bar);
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
        bar,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: <Widget>[
            for (final t in const <String>['12 × 8', 'youtube', 'weather', 'convert'])
              GestureDetector(onTap: tap, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.white.withAlpha(26), borderRadius: BorderRadius.circular(12)), child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 12)))),
          ]),
        ),
      ]);
    });
  }
}

// ───────────────────────── configuration sheet ─────────────────────────
void showWidgetConfig(BuildContext context, String id) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ConfigSheet(id: id),
  );
}

class _ConfigSheet extends StatelessWidget {
  const _ConfigSheet({required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: homeEngine,
      builder: (context, _) {
        final item = homeEngine.byId(id);
        if (item == null) return const SizedBox.shrink();
        final cfg = Map<String, dynamic>.from(item.config ?? const <String, dynamic>{});
        void set(String k, Object? v) => homeEngine.updateConfig(id, <String, dynamic>{...cfg, k: v});
        final radius = (cfg['radius'] as num?)?.toDouble() ?? 26;
        final tint = (cfg['tint'] as num?)?.toDouble() ?? .10;
        final k = item.kind ?? '';
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .82),
          decoration: const BoxDecoration(color: Color(0xF2141519), borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
          child: SafeArea(
            top: false,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), shrinkWrap: true, children: <Widget>[
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 14),
              Text('Configure widget', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              SettingsGroup(title: 'Look', children: <Widget>[
                SettingsSlider(title: 'Corner radius', value: radius, min: 8, max: 44, display: '${radius.round()}', onChanged: (v) => set('radius', v)),
                SettingsSlider(title: 'Glass tint', value: tint, min: 0, max: .5, display: '${(tint * 100).round()}%', onChanged: (v) => set('tint', v)),
              ]),
              if (k == 'clock')
                SettingsGroup(title: 'Clock', children: <Widget>[
                  SettingsSwitch(title: 'Analog face', value: cfg['analog'] == true, onChanged: (v) => set('analog', v)),
                  SettingsSwitch(title: 'Show seconds', value: cfg['seconds'] == true, onChanged: (v) => set('seconds', v)),
                  SettingsSwitch(title: '24-hour time', value: cfg['h24'] != false, onChanged: (v) => set('h24', v)),
                ]),
              if (k == 'appfolder') _folderPicker(context, cfg, set),
              if (k == 'photo') _photoPicker(context, cfg, set),
              if (k == 'video')
                SettingsGroup(title: 'Video', footer: 'Plays muted, loops, and pauses when the launcher is in the background.', children: <Widget>[
                  SettingsTile(
                    title: cfg['path'] == null ? 'Choose a video' : 'Replace video',
                    icon: Icons.video_library_rounded,
                    iconColor: const Color(0xFFFF9F0A),
                    onTap: () async {
                      final p = await Native.pickMedia(video: true);
                      if (p != null) set('path', p);
                    },
                  ),
                ]),
              if (k == 'countdown') _countdown(context, cfg, set),
              if (k == 'pomodoro')
                SettingsGroup(title: 'Focus timer', children: <Widget>[SettingsSlider(title: 'Minutes', value: ((cfg['minutes'] as num?) ?? 25).toDouble(), min: 5, max: 90, divisions: 17, display: '${((cfg['minutes'] as num?) ?? 25).round()}', onChanged: (v) => set('minutes', v.round()))]),
              Padding(padding: const EdgeInsets.only(top: 4), child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))),
            ]),
          ),
        );
      },
    );
  }

  Widget _folderPicker(BuildContext context, Map<String, dynamic> cfg, void Function(String, Object?) set) {
    final all = NotificationHub.i.allApps;
    final sel = ((cfg['pkgs'] as List?) ?? NotificationHub.i.allApps.where((a) => a.icon != null).take(4).map((a) => a.packageName).toList()).map((e) => e.toString()).toList();
    return SettingsGroup(title: 'App folder', footer: 'Tap to add or remove. Up to 16 apps; what shows depends on the widget size.', children: <Widget>[
      SettingsSwitch(title: 'Liquid glass tiles', subtitle: 'Real refraction on every tile (uses more GPU)', value: cfg['liquid'] == true, onChanged: (v) => set('liquid', v)),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
          for (final a in all)
            GestureDetector(
              onTap: () {
                final l = List<String>.from(sel);
                if (l.contains(a.packageName)) {
                  l.remove(a.packageName);
                } else if (l.length < 16) {
                  l.add(a.packageName);
                }
                set('pkgs', l);
              },
              child: Stack(clipBehavior: Clip.none, children: <Widget>[
                Opacity(opacity: sel.contains(a.packageName) ? 1 : .4, child: AppIcon(app: a, size: 46)),
                if (sel.contains(a.packageName)) const Positioned(right: -3, top: -3, child: CircleAvatar(radius: 9, backgroundColor: Color(0xFF34C759), child: Icon(Icons.check_rounded, size: 12, color: Colors.white))),
              ]),
            ),
        ]),
      ),
    ]);
  }

  Widget _photoPicker(BuildContext context, Map<String, dynamic> cfg, void Function(String, Object?) set) {
    final paths = ((cfg['paths'] as List?) ?? const <dynamic>[]).map((e) => e.toString()).toList();
    return SettingsGroup(title: 'Photos', footer: 'Photos are downscaled when added so the widget stays light.', children: <Widget>[
      SettingsTile(
        title: 'Add a photo',
        subtitle: '${paths.length} in slideshow',
        icon: Icons.add_photo_alternate_rounded,
        iconColor: const Color(0xFF34C759),
        onTap: () async {
          final p = await Native.pickMedia();
          if (p != null) set('paths', <String>[...paths, p]);
        },
      ),
      if (paths.isNotEmpty)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            for (final p in paths)
              GestureDetector(
                onLongPress: () => set('paths', paths.where((e) => e != p).toList()),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(p), width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 120, errorBuilder: (_, __, ___) => const SizedBox(width: 56, height: 56))),
              ),
          ]),
        ),
      if (paths.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Long-press a thumbnail to remove it', style: TextStyle(color: Colors.white54, fontSize: 12))),
      SettingsSlider(title: 'Change every', value: ((cfg['interval'] as num?) ?? 8).toDouble(), min: 3, max: 60, display: '${((cfg['interval'] as num?) ?? 8).round()} s', onChanged: (v) => set('interval', v.round())),
      SettingsSwitch(title: 'Fit whole photo', value: cfg['contain'] == true, onChanged: (v) => set('contain', v)),
    ]);
  }

  Widget _countdown(BuildContext context, Map<String, dynamic> cfg, void Function(String, Object?) set) {
    final ms = (cfg['date'] as num?)?.toInt();
    return SettingsGroup(title: 'Countdown', children: <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextFormField(initialValue: (cfg['title'] as String?) ?? '', style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Title', labelStyle: TextStyle(color: Colors.white54)), onChanged: (v) => set('title', v)),
      ),
      SettingsTile(
        title: 'Date',
        subtitle: ms == null ? 'Not set' : DateTime.fromMillisecondsSinceEpoch(ms).toString().substring(0, 10),
        icon: Icons.event_rounded,
        iconColor: const Color(0xFFFF9F0A),
        onTap: () async {
          final d = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 7)), firstDate: DateTime(2020), lastDate: DateTime(2100));
          if (d != null) {
            final all = <String, dynamic>{...cfg, 'date': d.millisecondsSinceEpoch, 'start': DateTime.now().millisecondsSinceEpoch};
            homeEngine.updateConfig(id, all);
          }
        },
      ),
    ]);
  }
}
