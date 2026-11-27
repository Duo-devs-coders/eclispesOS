import 'package:flutter/material.dart';
import '../../core/haptics.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';
import '../../glass/liquid_glass.dart';
import 'app_drawer.dart' show AppRectCallback;
import 'app_icon.dart';
import 'rect_util.dart';

/// Small safe expression evaluator for the search bar: + - * / ^ % and parentheses.
double? evalMath(String input) {
  final src = input.replaceAll('×', '*').replaceAll('÷', '/').replaceAll(' ', '').replaceAll(',', '.');
  if (src.length < 3) return null;
  if (!RegExp(r'^[0-9+\-*/().^%]+$').hasMatch(src)) return null;
  if (!RegExp(r'[0-9][+\-*/^%]').hasMatch(src)) return null; // needs an operator between numbers
  final p = _Parser(src);
  try {
    final v = p.parse();
    if (v.isNaN || v.isInfinite) return null;
    return v;
  } catch (_) {
    return null;
  }
}

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;

  double parse() {
    final v = _expr();
    if (i != s.length) throw const FormatException('trailing');
    return v;
  }

  double _expr() {
    var v = _term();
    while (i < s.length && (s[i] == '+' || s[i] == '-')) {
      final op = s[i++];
      final r = _term();
      v = op == '+' ? v + r : v - r;
    }
    return v;
  }

  double _term() {
    var v = _pow();
    while (i < s.length && (s[i] == '*' || s[i] == '/' || s[i] == '%')) {
      final op = s[i++];
      final r = _pow();
      if (op == '*') {
        v *= r;
      } else if (op == '/') {
        v /= r;
      } else {
        v %= r;
      }
    }
    return v;
  }

  double _pow() {
    final b = _unary();
    if (i < s.length && s[i] == '^') {
      i++;
      final e = _pow();
      var r = 1.0;
      final n = e.round();
      if ((e - n).abs() > 1e-9 || n.abs() > 1000) throw const FormatException('pow');
      for (var k = 0; k < n.abs(); k++) {
        r *= b;
      }
      return n < 0 ? 1 / r : r;
    }
    return b;
  }

  double _unary() {
    if (i < s.length && s[i] == '-') {
      i++;
      return -_unary();
    }
    if (i < s.length && s[i] == '+') {
      i++;
      return _unary();
    }
    return _atom();
  }

  double _atom() {
    if (i < s.length && s[i] == '(') {
      i++;
      final v = _expr();
      if (i >= s.length || s[i] != ')') throw const FormatException('paren');
      i++;
      return v;
    }
    final start = i;
    while (i < s.length && (RegExp(r'[0-9.]').hasMatch(s[i]))) {
      i++;
    }
    if (start == i) throw const FormatException('num');
    return double.parse(s.substring(start, i));
  }
}

String formatNumber(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
  var t = v.toStringAsFixed(8);
  t = t.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return t;
}

class _Cmd {
  const _Cmd(this.keys, this.label, this.panel, this.icon);
  final List<String> keys;
  final String label;
  final String panel;
  final IconData icon;
}

const List<_Cmd> _cmds = <_Cmd>[
  _Cmd(<String>['wifi', 'wi-fi', 'internet', 'network'], 'Wi-Fi & internet', 'wifi', Icons.wifi_rounded),
  _Cmd(<String>['bluetooth'], 'Bluetooth', 'bluetooth', Icons.bluetooth_rounded),
  _Cmd(<String>['airplane', 'flight'], 'Airplane mode', 'airplane', Icons.airplanemode_active_rounded),
  _Cmd(<String>['display', 'screen', 'brightness'], 'Display settings', 'display', Icons.brightness_6_rounded),
  _Cmd(<String>['sound', 'volume', 'ringtone'], 'Sound settings', 'sound', Icons.volume_up_rounded),
  _Cmd(<String>['location', 'gps'], 'Location', 'location', Icons.location_on_rounded),
  _Cmd(<String>['nfc'], 'NFC', 'nfc', Icons.nfc_rounded),
  _Cmd(<String>['do not disturb', 'dnd', 'focus'], 'Do Not Disturb', 'dnd', Icons.do_not_disturb_on_rounded),
  _Cmd(<String>['settings', 'system'], 'Android settings', 'settings', Icons.settings_rounded),
];

/// Spotlight-style search: apps, calculator, quick settings, and the web.
class SearchOverlay extends StatelessWidget {
  const SearchOverlay({super.key, required this.progress, required this.apps, required this.onLaunch, required this.onClose});
  final Animation<double> progress;
  final List<LauncherApp> apps;
  final AppRectCallback onLaunch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final p = progress.value.clamp(0.0, 1.0).toDouble();
        if (p <= .001) return const SizedBox.shrink();
        return Stack(fit: StackFit.expand, children: <Widget>[
          GestureDetector(onTap: onClose, child: ColoredBox(color: Colors.black.withAlpha((p * 120).round()))),
          Opacity(
            opacity: p,
            child: Transform.translate(
              offset: Offset(0, -26 * (1 - p)),
              child: _SearchBody(apps: apps, onLaunch: onLaunch, onClose: onClose),
            ),
          ),
        ]);
      },
    );
  }
}

class _SearchBody extends StatefulWidget {
  const _SearchBody({required this.apps, required this.onLaunch, required this.onClose});
  final List<LauncherApp> apps;
  final AppRectCallback onLaunch;
  final VoidCallback onClose;
  @override
  State<_SearchBody> createState() => _SearchBodyState();
}

class _SearchBodyState extends State<_SearchBody> {
  final TextEditingController _c = TextEditingController();
  String q = '';

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  List<LauncherApp> _matches() {
    final t = q.toLowerCase();
    final starts = <LauncherApp>[];
    final contains = <LauncherApp>[];
    for (final a in widget.apps) {
      final n = a.name.toLowerCase();
      if (n.startsWith(t)) {
        starts.add(a);
      } else if (n.contains(t) || a.packageName.toLowerCase().contains(t)) {
        contains.add(a);
      }
    }
    return <LauncherApp>[...starts, ...contains];
  }

  @override
  Widget build(BuildContext context) {
    final t = q.trim();
    final usage = Prefs.i.usage;
    final math = t.isEmpty ? null : evalMath(t);
    final matches = t.isEmpty ? <LauncherApp>[] : _matches();
    final suggested = t.isEmpty ? (widget.apps.where((a) => (usage[a.packageName] ?? 0) > 0).toList()..sort((a, b) => (usage[b.packageName] ?? 0).compareTo(usage[a.packageName] ?? 0))) : <LauncherApp>[];
    final cmds = t.isEmpty ? <_Cmd>[] : _cmds.where((c) => c.keys.any((k) => k.contains(t.toLowerCase()) || t.toLowerCase().contains(k))).toList();

    return SafeArea(
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Column(children: <Widget>[
            LiquidGlass(
              radius: 30,
              level: GlassLevel.hero,
              shadow: true,
              child: SizedBox(
                height: 58,
                child: Row(children: <Widget>[
                  const SizedBox(width: 18),
                  const Icon(Icons.search_rounded, color: Colors.white70),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _c,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: (v) => setState(() => q = v),
                      onSubmitted: (v) {
                        final m = _matches();
                        if (m.isNotEmpty) {
                          widget.onLaunch(m.first, Rect.fromCenter(center: MediaQuery.sizeOf(context).center(Offset.zero), width: 60, height: 60));
                        } else if (v.trim().isNotEmpty) {
                          Native.openUrl('https://www.google.com/search?q=${Uri.encodeQueryComponent(v.trim())}');
                          widget.onClose();
                        }
                      },
                      style: const TextStyle(color: Colors.white, fontSize: 18),
                      cursorColor: Colors.white,
                      decoration: const InputDecoration(border: InputBorder.none, hintText: 'Search apps, web, math…', hintStyle: TextStyle(color: Colors.white54), isCollapsed: true),
                    ),
                  ),
                  IconButton(onPressed: widget.onClose, icon: const Icon(Icons.close_rounded, color: Colors.white70)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                children: <Widget>[
                  if (math != null) _card(Icons.calculate_rounded, formatNumber(math), t, big: true),
                  if (suggested.isNotEmpty) ...<Widget>[
                    _title('Suggested'),
                    SizedBox(
                      height: 96,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: <Widget>[for (final a in suggested.take(8)) _chip(a)],
                      ),
                    ),
                  ],
                  if (t.isEmpty && suggested.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Column(children: <Widget>[
                        Icon(Icons.travel_explore_rounded, size: 54, color: Colors.white.withAlpha(90)),
                        const SizedBox(height: 10),
                        Text('Search apps, do math, jump to settings', style: TextStyle(color: Colors.white.withAlpha(140))),
                      ]),
                    ),
                  if (matches.isNotEmpty) _title('Apps'),
                  for (final a in matches.take(30)) _appRow(a),
                  for (final c in cmds) _card(c.icon, c.label, 'Open', onTap: () {
                    Native.openPanel(c.panel);
                    widget.onClose();
                  }),
                  if (t.isNotEmpty)
                    _card(Icons.public_rounded, 'Search the web for “$t”', 'Google', onTap: () {
                      Native.openUrl('https://www.google.com/search?q=${Uri.encodeQueryComponent(t)}');
                      widget.onClose();
                    }),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _title(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Text(s, style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w800, fontSize: 13)),
      );

  Widget _chip(LauncherApp a) => Builder(
        builder: (context) => GestureDetector(
          onTap: () => widget.onLaunch(a, globalRectOf(context)),
          child: SizedBox(
            width: 78,
            child: Column(children: <Widget>[
              AppIcon(app: a, size: 56),
              const SizedBox(height: 6),
              Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11)),
            ]),
          ),
        ),
      );

  Widget _appRow(LauncherApp a) => Builder(
        builder: (context) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptic.tap();
            widget.onLaunch(a, globalRectOf(context));
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Row(children: <Widget>[
              AppIcon(app: a, size: 46),
              const SizedBox(width: 14),
              Expanded(child: Text(a.name, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))),
              const Icon(Icons.north_east_rounded, color: Colors.white38, size: 18),
            ]),
          ),
        ),
      );

  Widget _card(IconData i, String title, String sub, {bool big = false, VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white.withAlpha(26), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white.withAlpha(24))),
            child: Row(children: <Widget>[
              Icon(i, color: Colors.white, size: big ? 30 : 24),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: big ? 32 : 16, fontWeight: big ? FontWeight.w300 : FontWeight.w600)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ]),
              ),
            ]),
          ),
        ),
      );
}
