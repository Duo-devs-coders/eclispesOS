import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/haptics.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';
import '../../glass/liquid_glass.dart';
import 'app_icon.dart';
import 'rect_util.dart';

typedef AppRectCallback = void Function(LauncherApp app, Rect rect);

/// Full-height glass app drawer. Its position is driven by [progress] (0 hidden … 1 open)
/// so it follows your finger when you swipe up on the home screen.
class AppDrawer extends StatefulWidget {
  const AppDrawer({
    super.key,
    required this.progress,
    required this.apps,
    required this.onLaunch,
    required this.onMenu,
    required this.onDrag,
    required this.onDragEnd,
    required this.onClose,
  });

  final Animation<double> progress;
  final List<LauncherApp> apps;
  final AppRectCallback onLaunch;
  final AppRectCallback onMenu;
  final ValueChanged<double> onDrag; // dy in px (positive = down)
  final ValueChanged<double> onDragEnd; // velocity px/s
  final VoidCallback onClose;

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _query = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _draggingClose = false;
  String? _bubbleLetter;

  static const double _headerH = 34;
  static const double _rowH = 108;
  static const int _cols = 4;

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _letterOf(LauncherApp a) {
    final c = a.name.isEmpty ? '#' : a.name[0].toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }

  // memoised grouping: recomputed only when the app list or the search text changes
  List<LauncherApp>? _mApps;
  String? _mQ;
  List<LauncherApp> _mFiltered = const <LauncherApp>[];
  Map<String, List<LauncherApp>> _mSections = const <String, List<LauncherApp>>{};
  List<LauncherApp> _mSuggested = const <LauncherApp>[];

  Map<String, List<LauncherApp>> _sections(List<LauncherApp> apps) {
    final m = <String, List<LauncherApp>>{};
    for (final a in apps) {
      m.putIfAbsent(_letterOf(a), () => <LauncherApp>[]).add(a);
    }
    final keys = m.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });
    return <String, List<LauncherApp>>{for (final k in keys) k: m[k]!};
  }

  double _offsetFor(String letter, Map<String, List<LauncherApp>> sections, double suggestedH) {
    var off = suggestedH;
    for (final e in sections.entries) {
      if (e.key == letter) break;
      off += _headerH + (e.value.length / _cols).ceil() * _rowH;
    }
    return off;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top + 10;
    return AnimatedBuilder(
      animation: widget.progress,
      builder: (context, child) {
        final p = widget.progress.value.clamp(0.0, 1.0).toDouble();
        if (p <= 0.001) return const SizedBox.shrink();
        return Stack(fit: StackFit.expand, children: <Widget>[
          if (p > .02) Positioned.fill(child: GestureDetector(onTap: widget.onClose, child: ColoredBox(color: Colors.black.withAlpha((p * 70).round())))),
          Positioned(
            left: 0,
            right: 0,
            top: top,
            bottom: 0,
            child: Transform.translate(offset: Offset(0, (1 - p) * (size.height - top)), child: child),
          ),
        ]);
      },
      child: _sheet(context),
    );
  }

  Widget _sheet(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final content = Material(
        type: MaterialType.transparency,
        child: Column(children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (d) => widget.onDrag(d.delta.dy),
            onVerticalDragEnd: (d) => widget.onDragEnd(d.primaryVelocity ?? 0),
            child: Column(children: <Widget>[
              const SizedBox(height: 10),
              Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(3))),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(23)),
                  child: Row(children: <Widget>[
                    const Icon(Icons.search_rounded, color: Colors.white70),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _query,
                        focusNode: _focus,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(color: Colors.white, fontSize: 16),
                        cursorColor: Colors.white,
                        decoration: const InputDecoration(border: InputBorder.none, hintText: 'Search apps', hintStyle: TextStyle(color: Colors.white54), isCollapsed: true),
                      ),
                    ),
                    if (_query.text.isNotEmpty)
                      GestureDetector(
                        onTap: () => setState(_query.clear),
                        child: const Icon(Icons.cancel_rounded, color: Colors.white54, size: 20),
                      ),
                  ]),
                ),
              ),
            ]),
          ),
          Expanded(child: _body(bottom)),
        ]),
      );
    return RepaintBoundary(
      child: Prefs.i.lite
          ? DecoratedBox(
              decoration: const BoxDecoration(color: Color(0xF2141416), borderRadius: BorderRadius.vertical(top: Radius.circular(38))),
              child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(38)), child: content),
            )
          : LiquidGlass(radius: 38, level: GlassLevel.sheet, tint: Colors.black.withAlpha(60), child: content),
    );
  }

  Widget _body(double bottom) {
    final q = _query.text.trim().toLowerCase();
    if (!identical(_mApps, widget.apps) || _mQ != q) {
      _mApps = widget.apps;
      _mQ = q;
      _mFiltered = q.isEmpty ? widget.apps : widget.apps.where((a) => a.name.toLowerCase().contains(q)).toList();
      _mSections = q.isNotEmpty ? <String, List<LauncherApp>>{} : _sections(_mFiltered);
      final usage = Prefs.i.usage;
      _mSuggested = q.isNotEmpty
          ? <LauncherApp>[]
          : (widget.apps.where((a) => (usage[a.packageName] ?? 0) > 0).toList()..sort((a, b) => (usage[b.packageName] ?? 0).compareTo(usage[a.packageName] ?? 0)))
              .take(4)
              .toList();
    }
    final filtered = _mFiltered;
    if (filtered.isEmpty) {
      return Center(child: Text('No apps match “${_query.text}”', style: const TextStyle(color: Colors.white60)));
    }
    final searching = q.isNotEmpty;
    final sections = _mSections;
    final suggested = _mSuggested;
    final suggestedH = suggested.isEmpty ? 0.0 : _headerH + _rowH;

    final slivers = <Widget>[];
    if (searching) {
      slivers.add(_grid(filtered));
    } else {
      if (suggested.isNotEmpty) {
        slivers.add(_header('Suggested'));
        slivers.add(_grid(suggested));
      }
      sections.forEach((letter, list) {
        slivers.add(_header(letter));
        slivers.add(_grid(list));
      });
    }
    slivers.add(SliverToBoxAdapter(child: SizedBox(height: bottom + 24)));

    return Stack(children: <Widget>[
      NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
            _draggingClose = true;
            widget.onDrag(-n.overscroll);
          } else if (n is ScrollEndNotification && _draggingClose) {
            _draggingClose = false;
            widget.onDragEnd(n.dragDetails?.primaryVelocity ?? 0);
          }
          return false;
        },
        child: ScrollConfiguration(
          behavior: const _NoGlow(),
          child: CustomScrollView(
            controller: _scroll,
            physics: const ClampingScrollPhysics(),
            cacheExtent: 400,
            slivers: slivers,
          ),
        ),
      ),
      if (!searching)
        Positioned(
          right: 2,
          top: 8,
          bottom: 40,
          child: _AzIndex(
            letters: sections.keys.toList(),
            onLetter: (l) {
              Haptic.tap();
              setState(() => _bubbleLetter = l);
              final target = _offsetFor(l, sections, suggestedH);
              _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
            },
            onEnd: () => setState(() => _bubbleLetter = null),
          ),
        ),
      if (_bubbleLetter != null)
        Center(
          child: Container(
            width: 84,
            height: 84,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.black.withAlpha(120), borderRadius: BorderRadius.circular(26)),
            child: Text(_bubbleLetter!, style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w700)),
          ),
        ),
    ]);
  }

  Widget _header(String t) => SliverToBoxAdapter(
        child: SizedBox(
          height: _headerH,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
            child: Text(t, style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: .6)),
          ),
        ),
      );

  Widget _grid(List<LauncherApp> list) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _cols, mainAxisExtent: _rowH),
          delegate: SliverChildBuilderDelegate(
            (context, i) => _DrawerTile(app: list[i], onLaunch: widget.onLaunch, onMenu: widget.onMenu),
            childCount: list.length,
          ),
        ),
      );
}

class _NoGlow extends ScrollBehavior {
  const _NoGlow();
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

class _DrawerTile extends StatefulWidget {
  const _DrawerTile({required this.app, required this.onLaunch, required this.onMenu});
  final LauncherApp app;
  final AppRectCallback onLaunch;
  final AppRectCallback onMenu;
  @override
  State<_DrawerTile> createState() => _DrawerTileState();
}

class _DrawerTileState extends State<_DrawerTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        setState(() => _down = false);
        widget.onLaunch(widget.app, globalRectOf(context));
      },
      onLongPress: () {
        Haptic.medium();
        widget.onMenu(widget.app, globalRectOf(context));
      },
      child: AnimatedScale(
        scale: _down ? .9 : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
          AppIcon(app: widget.app, size: 58, shadow: false),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(widget.app.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w500)),
          ),
        ]),
      ),
    );
  }
}

class _AzIndex extends StatelessWidget {
  const _AzIndex({required this.letters, required this.onLetter, required this.onEnd});
  final List<String> letters;
  final ValueChanged<String> onLetter;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      void pick(double dy) {
        if (letters.isEmpty) return;
        final i = (dy / c.maxHeight * letters.length).floor().clamp(0, letters.length - 1);
        onLetter(letters[i]);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (d) => pick(d.localPosition.dy),
        onVerticalDragUpdate: (d) => pick(d.localPosition.dy),
        onVerticalDragEnd: (_) => onEnd(),
        onTapDown: (d) => pick(d.localPosition.dy),
        onTapUp: (_) => onEnd(),
        child: SizedBox(
          width: 22,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              for (final l in letters)
                Text(l, style: TextStyle(color: Colors.white.withAlpha(150), fontSize: math.min(10.5, c.maxHeight / letters.length * .7), fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );
    });
  }
}
