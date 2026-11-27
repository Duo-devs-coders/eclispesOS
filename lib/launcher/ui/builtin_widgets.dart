import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/native.dart';
import '../../glass/liquid_glass.dart';
import '../../islands/notification_hub.dart';
import '../models/home_item.dart';
import 'more_widgets.dart';

const List<String> kBuiltinKinds = <String>['clock', 'date', 'battery', 'appfolder', 'photo', 'video', 'media', 'notes', 'todo', 'countdown', 'yearprogress', 'pomodoro', 'toggles', 'search'];

String builtinLabel(String kind) {
  switch (kind) {
    case 'clock':
      return 'Clock';
    case 'date':
      return 'Calendar';
    case 'battery':
      return 'Battery';
    case 'media':
      return 'Now Playing';
    case 'notes':
      return 'Quick Note';
    case 'appfolder':
      return 'App Folder';
    case 'photo':
      return 'Photos';
    case 'video':
      return 'Video';
    case 'todo':
      return 'To-do';
    case 'countdown':
      return 'Countdown';
    case 'yearprogress':
      return 'Year Progress';
    case 'pomodoro':
      return 'Focus Timer';
    case 'toggles':
      return 'Quick Toggles';
    default:
      return 'Search';
  }
}

/// Default grid size (cols x rows) for a built-in widget.
List<int> builtinSize(String kind) {
  switch (kind) {
    case 'clock':
      return <int>[2, 1];
    case 'date':
      return <int>[2, 2];
    case 'battery':
      return <int>[2, 1];
    case 'media':
      return <int>[4, 1];
    case 'notes':
    case 'photo':
    case 'video':
    case 'todo':
    case 'appfolder':
    case 'toggles':
      return <int>[2, 2];
    case 'countdown':
    case 'yearprogress':
    case 'pomodoro':
      return <int>[2, 1];
    default:
      return <int>[4, 1];
  }
}

const List<String> _days = <String>['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const List<String> _months = <String>['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

String two(int n) => n.toString().padLeft(2, '0');

/// Renders a built-in widget. Everything is real: time, date, battery level,
/// the active media session, and notes you type.
class BuiltinWidget extends StatelessWidget {
  const BuiltinWidget({super.key, required this.item, required this.onConfig, required this.onSearch, this.preview = false});
  final HomeItem item;
  final void Function(Map<String, dynamic>) onConfig;
  final VoidCallback onSearch;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final cfg = item.config ?? const <String, dynamic>{};
    final radius = (cfg['radius'] as num?)?.toDouble() ?? 26;
    final tintA = (cfg['tint'] as num?)?.toDouble() ?? .10;
    Widget body;
    switch (item.kind) {
      case 'clock':
        body = _Clock(analog: cfg['analog'] == true, wide: item.width >= 2);
        break;
      case 'date':
        body = const _DateCard();
        break;
      case 'battery':
        body = const _BatteryCard();
        break;
      case 'media':
        body = const _MediaCard();
        break;
      case 'notes':
        body = _Notes(text: (cfg['text'] as String?) ?? '', onSave: (t) => onConfig(<String, dynamic>{...cfg, 'text': t}));
        break;
      default:
        body = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: preview ? null : onSearch,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Row(children: <Widget>[
              Icon(Icons.search_rounded, color: Colors.white70),
              SizedBox(width: 10),
              Text('Search apps, web, math', style: TextStyle(color: Colors.white70, fontSize: 16, decoration: TextDecoration.none)),
            ]),
          ),
        );
    }
    final more = MoreWidgets.build(context, item, onConfig, preview, onSearch: onSearch);
    if (more != null) body = more;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: LiquidGlass(
        radius: radius,
        level: GlassLevel.card,
        tint: Colors.white.withValues(alpha: tintA),
        child: SizedBox.expand(child: DefaultTextStyle(style: const TextStyle(color: Colors.white, decoration: TextDecoration.none), child: body)),
      ),
    );
  }
}

class _Ticker extends StatefulWidget {
  const _Ticker({required this.builder});
  final Widget Function(DateTime now) builder;
  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  Timer? _t;
  DateTime _now = DateTime.now();
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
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

class _Clock extends StatelessWidget {
  const _Clock({required this.analog, required this.wide});
  final bool analog;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return _Ticker(builder: (now) {
      if (analog) {
        return Padding(padding: const EdgeInsets.all(10), child: CustomPaint(painter: _AnalogPainter(now)));
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${two(now.hour)}:${two(now.minute)}', style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w300, height: 1)),
          ),
          Text('${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1].substring(0, 3)}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ]),
      );
    });
  }
}

class _AnalogPainter extends CustomPainter {
  _AnalogPainter(this.now);
  final DateTime now;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;
    final tick = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1.5;
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r * .86), c + Offset(math.cos(a), math.sin(a)) * (r * .96), tick);
    }
    void hand(double ang, double len, double w, Color col) {
      canvas.drawLine(
        c,
        c + Offset(math.cos(ang - math.pi / 2), math.sin(ang - math.pi / 2)) * (r * len),
        Paint()
          ..color = col
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round,
      );
    }

    hand((now.hour % 12 + now.minute / 60) * math.pi / 6, .5, 4, Colors.white);
    hand((now.minute + now.second / 60) * math.pi / 30, .78, 3, Colors.white);
    hand(now.second * math.pi / 30, .85, 1.5, const Color(0xFFFF9F0A));
    canvas.drawCircle(c, 3.5, Paint()..color = const Color(0xFFFF9F0A));
  }

  @override
  bool shouldRepaint(covariant _AnalogPainter o) => o.now.second != now.second;
}

class _DateCard extends StatelessWidget {
  const _DateCard();
  @override
  Widget build(BuildContext context) {
    return _Ticker(builder: (now) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(_days[now.weekday - 1].toUpperCase(), style: const TextStyle(color: Color(0xFFFF6B5E), fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1)),
          Expanded(child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text('${now.day}', style: const TextStyle(fontSize: 70, fontWeight: FontWeight.w200, height: 1)))),
          Text('${_months[now.month - 1]} ${now.year}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ]),
      );
    });
  }
}

class _BatteryCard extends StatelessWidget {
  const _BatteryCard();
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationHub.i,
      builder: (context, _) {
        final b = NotificationHub.i.battery;
        final level = b?.level ?? 0;
        final color = b?.charging == true ? const Color(0xFF34C759) : (level <= 20 ? const Color(0xFFFF453A) : Colors.white);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: <Widget>[
            SizedBox(
              width: 52,
              height: 52,
              child: Stack(alignment: Alignment.center, children: <Widget>[
                CircularProgressIndicator(value: level / 100, strokeWidth: 5, color: color, backgroundColor: Colors.white24),
                Icon(b?.charging == true ? Icons.bolt_rounded : Icons.battery_std_rounded, size: 20, color: color),
              ]),
            ),
            const SizedBox(width: 14),
            Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(b == null ? '—' : '$level%', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
              Text(b?.charging == true ? 'Charging' : 'Battery', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ]),
        );
      },
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard();
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationHub.i,
      builder: (context, _) {
        final m = NotificationHub.i.media;
        final has = m != null && m.title.isNotEmpty;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 50,
                height: 50,
                child: m?.artwork != null
                    ? Image.memory(m!.artwork!, fit: BoxFit.cover, gaplessPlayback: true)
                    : Container(color: Colors.white24, child: const Icon(Icons.music_note_rounded, color: Colors.white70)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(has ? m!.title : 'Nothing playing', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(has ? m!.artist : 'Start music to control it here', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
              ]),
            ),
            IconButton(onPressed: Native.previous, icon: const Icon(Icons.skip_previous_rounded, color: Colors.white)),
            IconButton(onPressed: Native.playPause, icon: Icon(m?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 30)),
            IconButton(onPressed: Native.next, icon: const Icon(Icons.skip_next_rounded, color: Colors.white)),
          ]),
        );
      },
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes({required this.text, required this.onSave});
  final String text;
  final ValueChanged<String> onSave;

  Future<void> _edit(BuildContext context) async {
    final c = TextEditingController(text: text);
    final r = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Quick note'),
        content: TextField(controller: c, maxLines: 6, autofocus: true, decoration: const InputDecoration(hintText: 'Type anything…')),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (r != null) onSave(r);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _edit(context),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Row(children: <Widget>[
            const Icon(Icons.sticky_note_2_rounded, size: 16, color: Color(0xFFFFD60A)),
            const SizedBox(width: 6),
            Text('Note', style: TextStyle(color: Colors.white.withAlpha(170), fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          Expanded(
            child: Text(text.isEmpty ? 'Tap to write…' : text,
                overflow: TextOverflow.fade, style: TextStyle(fontSize: 14, height: 1.25, color: text.isEmpty ? Colors.white54 : Colors.white)),
          ),
        ]),
      ),
    );
  }
}
