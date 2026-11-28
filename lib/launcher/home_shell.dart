import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import '../glass/liquid_glass.dart';
import '../islands/island_host.dart';
import '../islands/notification_hub.dart';
import '../security/security_store.dart';
import '../settings/exclipse_settings.dart';
import '../widgets/widget_bridge.dart';
import '../widgets/widget_picker.dart';
import '../widgets/native_widget_view.dart';
import 'engine/home_engine.dart';
import 'engine/launch_lifecycle.dart';
import 'models/home_item.dart';
import 'ui/app_drawer.dart';
import 'ui/builtin_widgets.dart';
import 'ui/control_center.dart';
import 'ui/folder_overlay.dart';
import 'ui/home_tiles.dart';
import 'ui/launch_overlay.dart';
import 'ui/more_widgets.dart';
import '../lock/lock_screen.dart';
import 'ui/quick_menu.dart';
import 'ui/search_overlay.dart';
import 'ui/wallpaper.dart';

class _Geo {
  _Geo(this.size, this.pad) {
    dock = Rect.fromLTWH(14, size.height - pad.bottom - 12 - 88, size.width - 28, 88);
    grid = Rect.fromLTRB(12, pad.top + 54, size.width - 12, dock.top - 38);
    final cols = homeEngine.columns, rows = homeEngine.rows;
    cw = grid.width / cols;
    ch = grid.height / rows;
    dcw = dock.width / math.max(1, homeEngine.dockSlots);
  }
  final Size size;
  final EdgeInsets pad;
  late final Rect dock;
  late final Rect grid;
  late final double cw;
  late final double ch;
  late final double dcw;

  Rect rectOf(HomeItem i) {
    if (i.isDock) return Rect.fromLTWH(dock.left + i.x * dcw, dock.top, dcw, dock.height);
    final r = Rect.fromLTWH(grid.left + i.x * cw, grid.top + i.y * ch, i.width * cw, i.height * ch);
    return i.isFixed ? r.deflate(4) : r;
  }
}

class _Cell {
  const _Cell(this.page, this.x, this.y);
  final int page;
  final int x;
  final int y;
  @override
  bool operator ==(Object o) => o is _Cell && o.page == page && o.x == x && o.y == y;
  @override
  int get hashCode => Object.hash(page, x, y);
}

enum _Gesture { none, drawer, search, control, notif }

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.apps});
  final List<LauncherApp> apps;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  late List<LauncherApp> _apps = widget.apps;
  Set<String> _hidden = <String>{};
  Map<String, LauncherApp> _byPkg = <String, LauncherApp>{};

  late final AnimationController _drawer = AnimationController(vsync: this);
  late final AnimationController _search = AnimationController(vsync: this);
  late final AnimationController _cc = AnimationController(vsync: this);
  late final AnimationController _nc = AnimationController(vsync: this);
  late final AnimationController _jiggle = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  final PageController _pager = PageController();
  final ValueNotifier<double> _pageOffset = ValueNotifier<double>(0);
  final GlobalKey<LaunchOverlayState> _launchKey = GlobalKey<LaunchOverlayState>();
  final LauncherLifecycle _lifecycle = LauncherLifecycle();
  StreamSubscription<String>? _lifeSub;
  StreamSubscription<String>? _pkgSub;
  Timer? _pkgDebounce;

  int _page = 0;
  _Gesture _gm = _Gesture.none;
  Offset _gStart = Offset.zero;
  bool _gDecided = false;

  QuickMenuData? _menu;
  ({String id, Rect rect})? _folder;
  bool _picker = false;
  bool _locked = Prefs.i.lockEnabled;
  bool _unlocking = false;
  bool _homeMenu = false;
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Offset _waveOrigin = Offset.zero;

  // drag
  String? _dragId;
  Offset _grab = Offset.zero;
  final ValueNotifier<Offset> _dragPos = ValueNotifier<Offset>(Offset.zero);
  _Cell? _lastCell;
  Timer? _dwell;
  Timer? _edgeTimer;
  int _edgeDir = 0;
  String? _folderCand;
  String? _armId;
  Offset _armStart = Offset.zero;
  _Geo? _geo;

  @override
  void initState() {
    super.initState();
    for (final c in <AnimationController>[_drawer, _search, _cc, _nc]) {
      c.value = 0;
    }
    WidgetBridge.install();
    MoreWidgets.launcher = _launch;
    _index();
    homeEngine.addListener(_onEngine);
    Prefs.i.addListener(_onPrefs);
    _pager.addListener(() {
      if (_pager.hasClients && _pager.position.haveDimensions) _pageOffset.value = _pager.page ?? 0;
    });
    _lifecycle.start();
    _lifeSub = _lifecycle.events.listen((e) {
      if (e == 'home') _goHome();
    });
    _pkgSub = Native.packageChanges.listen((_) {
      _pkgDebounce?.cancel();
      _pkgDebounce = Timer(const Duration(milliseconds: 700), _reloadApps);
    });
    NotificationHub.i.setApps(_apps);
    NotificationHub.i.start();
    GlassGovernor.start();
    _boot();
  }

  Future<void> _boot() async {
    await homeEngine.load(cols: Prefs.i.columns, rws: Prefs.i.rows, dock: Prefs.i.dockSlots);
    homeEngine.syncApps(_apps, addNew: Prefs.i.addNewApps);
    await _loadHidden();
  }

  Future<void> _loadHidden() async {
    try {
      final c = await LauncherSecurityStore.instance.load();
      if (mounted) setState(() => _hidden = c.hiddenApps.toSet());
    } catch (_) {}
  }

  void _index() => _byPkg = <String, LauncherApp>{for (final a in _apps) a.packageName: a};

  Future<void> _reloadApps() async {
    final list = await Native.listApps();
    if (!mounted || list.isEmpty) return;
    setState(() {
      _apps = list;
      _index();
    });
    NotificationHub.i.setApps(list);
    homeEngine.syncApps(list, addNew: Prefs.i.addNewApps);
  }

  void _onEngine() {
    if (homeEngine.editMode) {
      if (!_jiggle.isAnimating) _jiggle.repeat();
    } else if (_jiggle.isAnimating) {
      _jiggle.stop();
    }
    if (mounted) setState(() {});
  }

  void _onPrefs() {
    if (homeEngine.columns != Prefs.i.columns || homeEngine.rows != Prefs.i.rows || homeEngine.dockSlots != Prefs.i.dockSlots) {
      homeEngine.setGrid(cols: Prefs.i.columns, rws: Prefs.i.rows, dock: Prefs.i.dockSlots);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    homeEngine.removeListener(_onEngine);
    Prefs.i.removeListener(_onPrefs);
    _lifeSub?.cancel();
    _pkgSub?.cancel();
    _pkgDebounce?.cancel();
    _dwell?.cancel();
    _edgeTimer?.cancel();
    _lifecycle.dispose();
    for (final c in <AnimationController>[_drawer, _search, _cc, _nc, _jiggle, _wave]) {
      c.dispose();
    }
    _pager.dispose();
    _pageOffset.dispose();
    _dragPos.dispose();
    super.dispose();
  }

  List<LauncherApp> get _visible => _apps.where((a) => !_hidden.contains(a.packageName)).toList();
  int get _pages => math.max(1, homeEngine.pageCount) + (_dragId != null ? 1 : 0);
  bool get _anyOverlay => _drawer.value > .02 || _search.value > .02 || _cc.value > .02 || _nc.value > .02 || _menu != null || _folder != null || _picker || _homeMenu;

  // ─────────────────────────── overlays ───────────────────────────
  void _settle(AnimationController c, bool open, double dpdt) {
    c.animateWith(SpringSimulation(
      SpringDescription(mass: 1, stiffness: 240 * Prefs.i.motionScale.clamp(.2, 1.6).toDouble(), damping: 26),
      c.value,
      open ? 1.0 : 0.0,
      dpdt,
    ));
  }

  void _closeOverlays() {
    _settle(_drawer, false, 0);
    _settle(_search, false, 0);
    _settle(_cc, false, 0);
    _settle(_nc, false, 0);
    setState(() {
      _menu = null;
      _folder = null;
      _picker = false;
      _homeMenu = false;
    });
  }

  void _goHome() {
    _closeOverlays();
    homeEngine.setEditMode(false);
    if (_pager.hasClients) _pager.animateToPage(0, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  void _openSettings() {
    _closeOverlays();
    Navigator.of(context)
        .push(PageRouteBuilder<void>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 320),
          pageBuilder: (_, __, ___) => ExclipseSettingsPage(apps: _apps),
          transitionsBuilder: (_, a, __, child) => FadeTransition(
            opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
            child: ScaleTransition(scale: Tween<double>(begin: .94, end: 1).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
          ),
        ))
        .then((_) {
      _loadHidden();
      if (mounted) setState(() {});
    });
  }

  void _launch(LauncherApp app, Rect rect) {
    _launchKey.currentState?.launch(app, rect);
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _settle(_drawer, false, 0);
      _settle(_search, false, 0);
      setState(() => _folder = null);
    });
  }

  // vertical gestures on the home screen
  void _gStartAt(DragStartDetails d) {
    _gm = _Gesture.none;
    _gDecided = false;
    _gStart = d.globalPosition;
  }

  void _gUpdate(DragUpdateDetails d, Size size, EdgeInsets pad) {
    if (homeEngine.editMode || _dragId != null || _anyOverlay && !_gDecided) return;
    if (!_gDecided) {
      final dy = d.globalPosition.dy - _gStart.dy;
      if (dy.abs() < 6) return;
      _gDecided = true;
      final topZone = _gStart.dy < pad.top + 96;
      if (dy < 0) {
        _gm = Prefs.i.gDrawer ? _Gesture.drawer : _Gesture.none;
      } else if (topZone && _gStart.dx > size.width * .5 && Prefs.i.gControl) {
        _gm = _Gesture.control;
      } else if (topZone && _gStart.dx <= size.width * .5 && Prefs.i.gNotif) {
        _gm = _Gesture.notif;
      } else if (Prefs.i.gSearch) {
        _gm = _Gesture.search;
      }
      if (_gm != _Gesture.none) Haptic.light();
    }
    final dy = d.delta.dy;
    switch (_gm) {
      case _Gesture.drawer:
        _drawer.value = (_drawer.value - dy / (size.height * .8)).clamp(0.0, 1.0).toDouble();
        break;
      case _Gesture.search:
        _search.value = (_search.value + dy / (size.height * .45)).clamp(0.0, 1.0).toDouble();
        break;
      case _Gesture.control:
        _cc.value = (_cc.value + dy / (size.height * .55)).clamp(0.0, 1.0).toDouble();
        break;
      case _Gesture.notif:
        _nc.value = (_nc.value + dy / (size.height * .55)).clamp(0.0, 1.0).toDouble();
        break;
      case _Gesture.none:
        break;
    }
  }

  void _gEnd(DragEndDetails d, Size size) {
    final v = d.primaryVelocity ?? 0;
    switch (_gm) {
      case _Gesture.drawer:
        _settle(_drawer, v < -300 || (_drawer.value > .4 && v < 300), -v / (size.height * .8));
        break;
      case _Gesture.search:
        _settle(_search, v > 300 || (_search.value > .4 && v > -300), v / (size.height * .45));
        break;
      case _Gesture.control:
        _settle(_cc, v > 300 || (_cc.value > .4 && v > -300), v / (size.height * .55));
        break;
      case _Gesture.notif:
        _settle(_nc, v > 300 || (_nc.value > .4 && v > -300), v / (size.height * .55));
        break;
      case _Gesture.none:
        break;
    }
    _gm = _Gesture.none;
  }

  // ─────────────────────────── menus ───────────────────────────
  void _showMenu(LauncherApp app, Rect rect, Offset global, {HomeItem? item, bool fromDrawer = false, List<MenuAction> extra = const <MenuAction>[]}) {
    Haptic.medium();
    final actions = <MenuAction>[
      if (fromDrawer && !homeEngine.items.any((i) => i.packageName == app.packageName && i.type == HomeItemType.app))
        MenuAction('Add to Home', Icons.add_to_home_screen_rounded, () => homeEngine.addApp(app.packageName)),
      if (item != null && !fromDrawer) MenuAction('Edit Home Screen', Icons.edit_rounded, () => homeEngine.setEditMode(true)),
      ...extra,
      MenuAction('App info', Icons.info_outline_rounded, () => Native.appInfo(app.packageName)),
      if (item != null && !fromDrawer && !Prefs.i.lockLayout) MenuAction('Remove from Home', Icons.remove_circle_outline_rounded, () => homeEngine.remove(item.id)),
      MenuAction('Uninstall', Icons.delete_outline_rounded, () => Native.uninstall(app.packageName), destructive: true),
    ];
    setState(() {
      _menu = QuickMenuData(app: app, anchor: rect, actions: actions);
      if (item != null && !fromDrawer && !Prefs.i.lockLayout) {
        _armId = item.id;
        _armStart = global;
      }
    });
  }

  void _closeMenu() => setState(() {
        _menu = null;
        _armId = null;
      });

  // ─────────────────────────── drag & drop ───────────────────────────
  void _startDrag(HomeItem item, Offset global) {
    if (Prefs.i.lockLayout) return;
    final g = _geo;
    if (g == null) return;
    Haptic.medium();
    homeEngine.setEditMode(true);
    homeEngine.beginDrag(item.id);
    final r = g.rectOf(item);
    setState(() {
      _dragId = item.id;
      _grab = global - r.topLeft;
      _menu = null;
      _armId = null;
      _lastCell = null;
      _folderCand = null;
    });
    _dragPos.value = global;
  }

  _Cell _cellAt(HomeItem item, Offset pos, _Geo g) {
    final tl = pos - _grab;
    if (!item.isFixed && pos.dy > g.dock.top - 8 && pos.dy < g.dock.bottom + 20) {
      final x = ((pos.dx - g.dock.left) / g.dcw).floor().clamp(0, homeEngine.dockSlots - 1);
      return _Cell(HomeItem.dockPage, x, 0);
    }
    if (item.isFixed) {
      final x = ((tl.dx - g.grid.left) / g.cw).round().clamp(0, homeEngine.columns - item.width);
      final y = ((tl.dy - g.grid.top) / g.ch).round().clamp(0, homeEngine.rows - item.height);
      return _Cell(_page, x, y);
    }
    final x = ((pos.dx - g.grid.left) / g.cw).floor().clamp(0, homeEngine.columns - 1);
    final y = ((pos.dy - g.grid.top) / g.ch).floor().clamp(0, homeEngine.rows - 1);
    return _Cell(_page, x, y);
  }

  void _onPointerMove(PointerMoveEvent e, Size size) {
    if (_dragId == null) {
      if (_menu != null && _armId != null && (e.position - _armStart).distance > 16) {
        final it = homeEngine.byId(_armId!);
        if (it != null) _startDrag(it, e.position);
      }
      return;
    }
    _dragPos.value = e.position;
    // page edge hover
    final dir = e.position.dx < 26 ? -1 : (e.position.dx > size.width - 26 ? 1 : 0);
    if (dir != _edgeDir) {
      _edgeDir = dir;
      _edgeTimer?.cancel();
      if (dir != 0) _edgeTimer = Timer(const Duration(milliseconds: 520), _edgeStep);
    }
    _evalCell();
  }

  void _edgeStep() {
    if (_dragId == null || _edgeDir == 0) return;
    final next = _page + _edgeDir;
    if (next >= 0 && next < _pages) {
      _pager.animateToPage(next, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      Haptic.light();
      _lastCell = null;
    }
    _edgeTimer = Timer(const Duration(milliseconds: 900), _edgeStep);
  }

  void _evalCell() {
    final g = _geo;
    final id = _dragId;
    if (g == null || id == null) return;
    final item = homeEngine.byId(id);
    if (item == null) return;
    final c = _cellAt(item, _dragPos.value, g);
    if (c == _lastCell) return;
    _lastCell = c;
    _dwell?.cancel();
    if (_folderCand != null) setState(() => _folderCand = null);
    final occId = homeEngine.itemAt(c.page, c.x, c.y);
    final occ = occId == null ? null : homeEngine.byId(occId);
    final canFolder = item.type == HomeItemType.app && occ != null && !occ.isFixed && c.page >= 0;
    if (canFolder) {
      _dwell = Timer(const Duration(milliseconds: 420), () {
        if (_dragId == null) return;
        final cell = Rect.fromLTWH(g.grid.left + c.x * g.cw, g.grid.top + c.y * g.ch, g.cw, g.ch);
        final centered = (cell.center - _dragPos.value).distance < math.min(g.cw, g.ch) * .3;
        if (centered) {
          Haptic.light();
          setState(() => _folderCand = occ.id);
        } else {
          homeEngine.previewMove(c.page, c.x, c.y);
        }
      });
    } else {
      _dwell = Timer(const Duration(milliseconds: 110), () {
        if (_dragId != null) homeEngine.previewMove(c.page, c.x, c.y);
      });
    }
  }

  void _onPointerUp() {
    _armId = null;
    if (_dragId == null) return;
    final pending = _dwell?.isActive == true;
    _dwell?.cancel();
    _edgeTimer?.cancel();
    _edgeDir = 0;
    final c = _lastCell;
    if (pending && _folderCand == null && c != null) homeEngine.previewMove(c.page, c.x, c.y);
    final cand = _folderCand;
    final at = _dragPos.value;
    homeEngine.drop(folderTarget: cand);
    Haptic.light();
    if (Prefs.i.motionScale > .05) {
      _waveOrigin = at;
      _wave.forward(from: 0);
    }
    setState(() {
      _dragId = null;
      _folderCand = null;
      _lastCell = null;
    });
  }

  // ─────────────────────────── adding things ───────────────────────────
  void _addBuiltin(String kind) {
    final s = builtinSize(kind);
    homeEngine.addWidget(HomeItem(
      id: 'b_${kind}_${DateTime.now().millisecondsSinceEpoch}',
      type: HomeItemType.builtin,
      page: 0,
      x: 0,
      y: 0,
      width: s[0].clamp(1, homeEngine.columns),
      height: s[1].clamp(1, homeEngine.rows),
      kind: kind,
    ));
    setState(() => _picker = false);
  }

  void _addNative(int id, dynamic info) {
    final g = _geo;
    final dpCell = g == null ? 80.0 : g.cw;
    final dpRow = g == null ? 90.0 : g.ch;
    final w = ((info.minWidth as int) / dpCell).ceil().clamp(1, homeEngine.columns);
    final h = ((info.minHeight as int) / dpRow).ceil().clamp(1, homeEngine.rows);
    homeEngine.addWidget(HomeItem(id: 'w_${id}_${DateTime.now().millisecondsSinceEpoch}', type: HomeItemType.widget, page: 0, x: 0, y: 0, width: w, height: h, widgetId: id));
    setState(() => _picker = false);
  }

  void _removeItem(HomeItem i) {
    Haptic.light();
    if (i.type == HomeItemType.widget && i.widgetId != null) WidgetBridge.deleteWidget(i.widgetId!);
    homeEngine.remove(i.id);
  }

  // ─────────────────────────── building items ───────────────────────────
  Widget _content(HomeItem i, Rect r, {bool proxy = false}) {
    final editing = homeEngine.editMode && !proxy;
    final phase = (i.id.hashCode % 100) / 100.0;
    final cell = Size(r.width / i.width, r.height / i.height);
    Widget body;
    switch (i.type) {
      case HomeItemType.app:
        final app = _byPkg[i.packageName];
        if (app == null || _hidden.contains(app.packageName)) return const SizedBox.shrink();
        body = HomeAppTile(
          app: app,
          cell: cell,
          editing: editing,
          highlight: _folderCand == i.id,
          showLabel: Prefs.i.showLabels && !i.isDock,
          onTap: (rect) => _launch(app, rect),
          onLongPress: (rect, g) => homeEngine.editMode ? _startDrag(i, g) : _showMenu(app, rect, g, item: i),
        );
        break;
      case HomeItemType.folder:
        final apps = homeEngine.folderApps(i.id).map((p) => _byPkg[p]).whereType<LauncherApp>().where((a) => !_hidden.contains(a.packageName)).toList();
        body = FolderTile(
          name: i.folderName ?? 'Folder',
          apps: apps,
          cell: cell,
          editing: editing,
          highlight: _folderCand == i.id,
          showLabel: Prefs.i.showLabels,
          onTap: (rect) => setState(() => _folder = (id: i.id, rect: rect)),
          onLongPress: (rect, g) {
            if (!homeEngine.editMode) homeEngine.setEditMode(true);
            _startDrag(i, g);
          },
        );
        break;
      case HomeItemType.builtin:
        body = BuiltinWidget(item: i, onConfig: (cfg) => homeEngine.updateConfig(i.id, cfg), onSearch: () => _settle(_search, true, 0));
        break;
      case HomeItemType.widget:
        body = i.widgetId == null ? const SizedBox.shrink() : NativeWidgetView(widgetId: i.widgetId!);
        break;
    }
    if (proxy) return body;
    if (i.isFixed && editing) {
      body = Stack(clipBehavior: Clip.none, children: <Widget>[
        Positioned.fill(child: IgnorePointer(child: body)),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (d) => _startDrag(i, d.globalPosition),
            onTap: i.type == HomeItemType.builtin ? () => showWidgetConfig(context, i.id) : null,
            child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: Colors.white38, width: 1.4))),
          ),
        ),
        Positioned(
          right: -4,
          bottom: -4,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) => _resizeBy(i, d.delta),
            onPanEnd: (_) => _resizeAcc = Offset.zero,
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: const <BoxShadow>[BoxShadow(blurRadius: 8, color: Color(0x66000000))]),
                child: const Icon(Icons.open_in_full_rounded, size: 12, color: Colors.black87),
              ),
            ),
          ),
        ),
      ]);
    }
    return JiggleBox(
      editing: editing,
      animation: _jiggle,
      phase: phase,
      onRemove: editing && !Prefs.i.lockLayout ? () => _removeItem(i) : null,
      child: body,
    );
  }

  Offset _resizeAcc = Offset.zero;
  void _resizeBy(HomeItem i, Offset delta) {
    final g = _geo;
    if (g == null) return;
    _resizeAcc += delta;
    final cur = homeEngine.byId(i.id) ?? i;
    final dw = (_resizeAcc.dx / g.cw).round();
    final dh = (_resizeAcc.dy / g.ch).round();
    if (dw == 0 && dh == 0) return;
    homeEngine.resizeWidget(i.id, cur.width + dw, cur.height + dh);
    _resizeAcc = Offset(_resizeAcc.dx - dw * g.cw, _resizeAcc.dy - dh * g.ch);
    Haptic.light();
  }

  /// Ripple that rolls outward from where an icon was dropped.
  Widget _waved(Rect r, Widget child) {
    return AnimatedBuilder(
      animation: _wave,
      child: child,
      builder: (context, c) {
        if (!_wave.isAnimating) return c!;
        final d = (r.center - _waveOrigin);
        final dist = d.distance;
        final phase = _wave.value * 1.9 - dist / 620;
        if (phase <= 0 || phase >= 1) return c!;
        final k = math.sin(phase * math.pi) * (1 - .45 * phase);
        final dir = dist < 1 ? Offset.zero : d / dist;
        return Transform.translate(offset: dir * (9 * k), child: Transform.scale(scale: 1 + .16 * k, child: c));
      },
    );
  }

  Widget _page0(int p, _Geo g) {
    final items = homeEngine.pageItems(p);
    return Stack(children: <Widget>[
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () {
            if (!homeEngine.editMode && !_anyOverlay) {
              Haptic.medium();
              setState(() => _homeMenu = true);
            }
          },
          onTap: () {
            if (_anyOverlay) _closeOverlays();
          },
        ),
      ),
      for (final i in items)
        AnimatedPositioned(
          key: ValueKey<String>(i.id),
          duration: Duration(milliseconds: (260 * Prefs.i.motionScale.clamp(0.0, 1.5).toDouble()).round()),
          curve: Curves.easeOutCubic,
          left: g.rectOf(i).left,
          top: g.rectOf(i).top,
          width: g.rectOf(i).width,
          height: g.rectOf(i).height,
          child: _waved(g.rectOf(i), Opacity(opacity: i.id == _dragId ? 0 : 1, child: _content(i, g.rectOf(i)))),
        ),
    ]);
  }

  Widget _dock(_Geo g) {
    final items = homeEngine.pageItems(HomeItem.dockPage);
    return Stack(children: <Widget>[
      Positioned.fromRect(
        rect: g.dock,
        child: Prefs.i.dockGlass
            ? LiquidGlass(radius: 34, level: GlassLevel.card, shadow: true, child: const SizedBox.expand())
            : DecoratedBox(decoration: BoxDecoration(color: Colors.white.withAlpha(26), borderRadius: BorderRadius.circular(34))),
      ),
      for (final i in items)
        AnimatedPositioned(
          key: ValueKey<String>('d_${i.id}'),
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          left: g.rectOf(i).left,
          top: g.rectOf(i).top,
          width: g.rectOf(i).width,
          height: g.rectOf(i).height,
          child: _waved(g.rectOf(i), Opacity(opacity: i.id == _dragId ? 0 : 1, child: _content(i, g.rectOf(i)))),
        ),
    ]);
  }

  Widget _dots(_Geo g) {
    final n = _pages;
    if (n <= 1) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      right: 0,
      top: g.dock.top - 26,
      child: ValueListenableBuilder<double>(
        valueListenable: _pageOffset,
        builder: (context, off, _) => Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
          for (var k = 0; k < n; k++)
            Builder(builder: (context) {
              final t = (1 - (off - k).abs()).clamp(0.0, 1.0).toDouble();
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 3.5),
                width: 7 + 9 * t,
                height: 7,
                decoration: BoxDecoration(color: Colors.white.withAlpha((90 + 165 * t).round()), borderRadius: BorderRadius.circular(4)),
              );
            }),
        ]),
      ),
    );
  }

  Widget _editBar(EdgeInsets pad) {
    return Positioned(
      left: 16,
      right: 16,
      top: pad.top + 6,
      child: AnimatedSlide(
        offset: homeEngine.editMode ? Offset.zero : const Offset(0, -2),
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutBack,
        child: AnimatedOpacity(
          opacity: homeEngine.editMode ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: IgnorePointer(
            ignoring: !homeEngine.editMode,
            child: Row(children: <Widget>[
              _pill(Icons.widgets_rounded, 'Widgets', () => setState(() => _picker = true)),
              const SizedBox(width: 8),
              _pill(Icons.tune_rounded, 'Settings', _openSettings),
              const Spacer(),
              _pill(Icons.check_rounded, 'Done', () {
                Haptic.light();
                homeEngine.setEditMode(false);
              }, strong: true),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, VoidCallback onTap, {bool strong = false}) {
    return GestureDetector(
      onTap: onTap,
      child: LiquidGlass(
        radius: 22,
        level: GlassLevel.card,
        interactive: true,
        tint: strong ? const Color(0x663B82F6) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Icon(icon, size: 17, color: Colors.white),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }

  Widget _gated(AnimationController c, Widget Function() build) {
    return AnimatedBuilder(animation: c, builder: (context, _) => c.value > .002 ? build() : const SizedBox.shrink());
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final g = _Geo(size, pad);
    _geo = g;
    final pages = _pages;
    final visible = _visible;

    final homeLayer = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerMove: (e) => _onPointerMove(e, size),
      onPointerUp: (_) => _onPointerUp(),
      onPointerCancel: (_) => _onPointerUp(),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragStart: _gStartAt,
        onVerticalDragUpdate: (d) => _gUpdate(d, size, pad),
        onVerticalDragEnd: (d) => _gEnd(d, size),
        child: Stack(children: <Widget>[
          Positioned.fill(
            child: PageView.builder(
              controller: _pager,
              itemCount: pages,
              physics: (_dragId != null || _anyOverlay) ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
              onPageChanged: (p) {
                _page = p;
                _lastCell = null;
                if (_dragId != null) _evalCell();
                Haptic.light();
              },
              itemBuilder: (context, p) => _page0(p, g),
            ),
          ),
          _dots(g),
          _dock(g),
        ]),
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _locked) return;
        if (_anyOverlay) {
          _closeOverlays();
        } else if (homeEngine.editMode) {
          homeEngine.setEditMode(false);
        } else if (_page != 0 && _pager.hasClients) {
          _pager.animateToPage(0, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: <Widget>[
          WallpaperLayer(pageOffset: _pageOffset, pages: pages),
          AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[_drawer, _search, _cc, _nc]),
            builder: (context, child) {
              final m = math.max(math.max(_drawer.value, _search.value), math.max(_cc.value, _nc.value)).clamp(0.0, 1.0).toDouble();
              Widget w = Transform.scale(scale: 1 - .07 * m, child: Opacity(opacity: 1 - .35 * m, child: child));
              if (Prefs.i.depthBlur && m > .02) {
                w = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 14 * m, sigmaY: 14 * m, tileMode: TileMode.decal), child: w);
              }
              return w;
            },
            child: TickerMode(enabled: !(_locked && !_unlocking), child: Offstage(offstage: _locked && !_unlocking, child: homeLayer)),
          ),
          _editBar(pad),
          _gated(_drawer, () => AppDrawer(
                progress: _drawer,
                apps: visible,
                onLaunch: _launch,
                onMenu: (app, rect) => _showMenu(app, rect, rect.center, fromDrawer: true),
                onDrag: (dy) => _drawer.value = (_drawer.value - dy / (size.height * .8)).clamp(0.0, 1.0).toDouble(),
                onDragEnd: (v) => _settle(_drawer, v < 200 && (_drawer.value > .5 || v < -300), -v / (size.height * .8)),
                onClose: () => _settle(_drawer, false, 0),
              )),
          _gated(_search, () => SearchOverlay(progress: _search, apps: visible, onLaunch: _launch, onClose: () => _settle(_search, false, 0))),
          _gated(_nc, () => NotificationCenterOverlay(
                progress: _nc,
                onDrag: (dy) => _nc.value = (_nc.value + dy / (size.height * .55)).clamp(0.0, 1.0).toDouble(),
                onDragEnd: (v) => _settle(_nc, v > 300 || (_nc.value > .5 && v > -300), v / (size.height * .55)),
                onClose: () => _settle(_nc, false, 0),
              )),
          _gated(_cc, () => ControlCenterOverlay(
                progress: _cc,
                onDrag: (dy) => _cc.value = (_cc.value + dy / (size.height * .55)).clamp(0.0, 1.0).toDouble(),
                onDragEnd: (v) => _settle(_cc, v > 300 || (_cc.value > .5 && v > -300), v / (size.height * .55)),
                onClose: () => _settle(_cc, false, 0),
                onSettings: _openSettings,
                onNotifications: () {
                  _settle(_cc, false, 0);
                  _settle(_nc, true, 0);
                },
              )),
          if (_folder != null) _folderOverlay(),
          if (_menu != null) QuickMenuOverlay(data: _menu!, onClose: _closeMenu),
          if (_picker)
            Positioned.fill(
              child: WidgetPicker(onBuiltin: _addBuiltin, onNative: _addNative, onClose: () => setState(() => _picker = false)),
            ),
          if (_dragId != null) _dragProxy(g),
          _glassNotice(pad),
          if (_homeMenu) _homeMenuView(size, pad),
          LaunchOverlay(key: _launchKey, lifecycle: _lifecycle.events),
          if (_locked)
            Positioned.fill(
              child: LockScreen(
                apps: _apps,
                onUnlockStart: () => setState(() => _unlocking = true),
                onUnlocked: () => setState(() {
                  _locked = false;
                  _unlocking = false;
                }),
                onApp: (a) {
                  setState(() {
                    _locked = false;
                    _unlocking = false;
                  });
                  WidgetsBinding.instance.addPostFrameCallback((_) => _launch(a, Rect.fromCenter(center: Offset(size.width / 2, size.height / 2), width: 60, height: 60)));
                },
              ),
            ),
          const IslandHost(),
        ]),
      ),
    );
  }

  Widget _homeMenuView(Size size, EdgeInsets pad) {
    final p = Prefs.i;
    void close() => setState(() => _homeMenu = false);
    Widget action(IconData icon, String label, VoidCallback f) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptic.tap();
              close();
              f();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                Container(width: 46, height: 46, decoration: BoxDecoration(color: Colors.white.withAlpha(34), shape: BoxShape.circle), child: Icon(icon, color: Colors.white, size: 22)),
                const SizedBox(height: 6),
                Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );
    Widget stepper(String label, int v, VoidCallback minus, VoidCallback plus) => Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
            Text('$label ', style: const TextStyle(fontSize: 13, color: Colors.white70)),
            GestureDetector(onTap: minus, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.remove_circle_outline_rounded, size: 22))),
            SizedBox(width: 22, child: Center(child: Text('$v', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)))),
            GestureDetector(onTap: plus, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.add_circle_outline_rounded, size: 22))),
          ]),
        );
    Widget chip(IconData icon, String label, VoidCallback f) => GestureDetector(
          onTap: () {
            Haptic.tap();
            f();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(16)),
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[Icon(icon, size: 17), const SizedBox(width: 6), Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))]),
          ),
        );
    final shapes = <IconShape, String>{IconShape.squircle: 'Squircle', IconShape.rounded: 'Rounded', IconShape.circle: 'Circle', IconShape.square: 'Square'};
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: close,
        child: Stack(children: <Widget>[
          Positioned(
            left: 14,
            right: 14,
            bottom: pad.bottom + 112,
            child: GestureDetector(
              onTap: () {},
              child: LiquidGlass(
                radius: 30,
                level: GlassLevel.hero,
                shadow: true,
                child: DefaultTextStyle(
                  style: const TextStyle(color: Colors.white, decoration: TextDecoration.none),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
                    child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                      Row(children: <Widget>[
                        action(Icons.widgets_rounded, 'Widgets', () => setState(() {
                              homeEngine.setEditMode(true);
                              _picker = true;
                            })),
                        action(Icons.wallpaper_rounded, 'Wallpaper', () async {
                          final path = await Native.pickImage();
                          if (path != null) {
                            p.wallpaperPath = path;
                            p.wallpaper = WallpaperKind.image;
                          }
                        }),
                        action(Icons.edit_rounded, 'Edit', () => homeEngine.setEditMode(true)),
                        action(Icons.lock_rounded, 'Lock', () => setState(() => _locked = true)),
                      ]),
                      Divider(height: 1, color: Colors.white.withAlpha(30)),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: <Widget>[
                          const SizedBox(width: 8),
                          Expanded(child: Text('Page ${math.min(_page + 1, homeEngine.pageCount)} of ${homeEngine.pageCount}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
                          chip(Icons.add_rounded, 'Add page', () => homeEngine.addPage()),
                          const SizedBox(width: 8),
                          chip(Icons.delete_outline_rounded, 'Remove', () {
                            if (homeEngine.pageCount <= 1) return;
                            homeEngine.removePage(math.min(_page, homeEngine.pageCount - 1));
                            if (_pager.hasClients && _page >= homeEngine.pageCount) _pager.animateToPage(homeEngine.pageCount - 1, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                          }),
                        ]),
                      ),
                      Row(children: <Widget>[
                        stepper('Columns', p.columns, () => p.columns = (p.columns - 1).clamp(3, 6), () => p.columns = (p.columns + 1).clamp(3, 6)),
                        stepper('Rows', p.rows, () => p.rows = (p.rows - 1).clamp(4, 8), () => p.rows = (p.rows + 1).clamp(4, 8)),
                      ]),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: <Widget>[
                          for (final e in shapes.entries)
                            GestureDetector(
                              onTap: () {
                                Haptic.tap();
                                p.iconShape = e.key;
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(color: p.iconShape == e.key ? Colors.white.withAlpha(70) : Colors.white.withAlpha(24), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.iconShape == e.key ? Colors.white70 : Colors.transparent)),
                                child: Text(e.value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                              ),
                            ),
                        ]),
                      ),
                      Row(children: <Widget>[
                        const SizedBox(width: 6),
                        chip(Icons.home_rounded, 'Default launcher', () {
                          close();
                          Native.openHomeSettings();
                        }),
                        const Spacer(),
                        chip(Icons.tune_rounded, 'More settings', () {
                          close();
                          _openSettings();
                        }),
                        const SizedBox(width: 6),
                      ]),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _folderOverlay() {
    final f = _folder!;
    final item = homeEngine.byId(f.id);
    if (item == null) return const SizedBox.shrink();
    final apps = homeEngine.folderApps(f.id).map((p) => _byPkg[p]).whereType<LauncherApp>().where((a) => !_hidden.contains(a.packageName)).toList();
    return FolderOverlay(
      name: item.folderName ?? 'Folder',
      apps: apps,
      anchor: f.rect,
      onClose: () => setState(() => _folder = null),
      onRename: (n) => homeEngine.renameFolder(f.id, n),
      onLaunch: _launch,
      onMenu: (app, rect) => _showMenu(app, rect, rect.center, extra: <MenuAction>[
        MenuAction('Remove from Folder', Icons.output_rounded, () {
          homeEngine.removeFromFolder(f.id, app.packageName);
          setState(() => _folder = null);
        }),
      ]),
    );
  }

  Widget _dragProxy(_Geo g) {
    final item = homeEngine.byId(_dragId!);
    if (item == null) return const SizedBox.shrink();
    final r = g.rectOf(item);
    return ValueListenableBuilder<Offset>(
      valueListenable: _dragPos,
      builder: (context, pos, _) {
        final tl = pos - _grab;
        return Positioned(
          left: tl.dx,
          top: tl.dy,
          width: r.width,
          height: r.height,
          child: IgnorePointer(
            child: Transform.scale(
              scale: 1.1,
              child: DecoratedBox(
                decoration: BoxDecoration(boxShadow: const <BoxShadow>[BoxShadow(blurRadius: 24, color: Color(0x66000000), offset: Offset(0, 10))], borderRadius: BorderRadius.circular(item.isFixed ? 24 : 20)),
                child: _content(item, r, proxy: true),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _glassNotice(EdgeInsets pad) {
    return ValueListenableBuilder<String?>(
      valueListenable: GlassGovernor.notice,
      builder: (context, msg, _) {
        return Positioned(
          left: 24,
          right: 24,
          bottom: pad.bottom + 120,
          child: IgnorePointer(
            ignoring: msg == null,
            child: AnimatedSlide(
              offset: msg == null ? const Offset(0, 1.5) : Offset.zero,
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutBack,
              child: AnimatedOpacity(
                opacity: msg == null ? 0 : 1,
                duration: const Duration(milliseconds: 240),
                child: GestureDetector(
                  onTap: () => GlassGovernor.notice.value = null,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: const Color(0xE61C1C20), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white12)),
                    child: Row(children: <Widget>[
                      const Icon(Icons.speed_rounded, color: Color(0xFFFFC857), size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(msg ?? '', style: const TextStyle(color: Colors.white, fontSize: 13))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
