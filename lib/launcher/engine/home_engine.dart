import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/native.dart';
import '../models/home_item.dart';

/// Layout engine: pages + dock, iOS-style flow for apps/folders (reorder by insertion,
/// overflow rolls to the next page), free rectangles for widgets, folders, persistence.
class HomeEngine extends ChangeNotifier {
  int columns = 4;
  int rows = 6;
  int dockSlots = 4;

  bool editMode = false;
  String? dragId;
  List<HomeItem> _items = <HomeItem>[];
  List<HomeItem>? _snapshot;
  final Map<String, List<String>> _folders = <String, List<String>>{};
  Set<String> _known = <String>{};
  Timer? _saveTimer;
  bool ready = false;

  static const _kItems = 'exclipse.home.items.v3';
  static const _kFolders = 'exclipse.home.folders.v3';
  static const _kKnown = 'exclipse.home.known.v3';
  static const _kV2Items = 'exclipse.home.items.v2';
  static const _kV2Folders = 'exclipse.home.folders.v2';

  List<HomeItem> get items => List<HomeItem>.unmodifiable(_items);
  List<HomeItem> pageItems(int page) => _items.where((i) => i.page == page).toList();
  List<String> folderApps(String id) => List<String>.unmodifiable(_folders[id] ?? const <String>[]);

  int get pageCount {
    var m = 0;
    for (final i in _items) {
      if (i.page > m) m = i.page;
    }
    return m + 1 > minPages ? m + 1 : minPages;
  }

  int minPages = 1;

  void addPage() {
    minPages = pageCount + 1;
    _save();
    notifyListeners();
  }

  /// Removes page [p]: its apps return to the drawer, later pages shift down.
  void removePage(int p) {
    if (pageCount <= 1) return;
    _items = _items.where((i) => i.page != p).toList();
    _items = _items.map((i) => i.page > p ? i.copyWith(page: i.page - 1) : i).toList();
    for (final id in _folders.keys.toList()) {
      if (byId(id) == null) _folders.remove(id);
    }
    minPages = pageCount - 1 < 1 ? 1 : pageCount - 1;
    _save();
    notifyListeners();
  }

  HomeItem? byId(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  // ───────────── load / save ─────────────
  Future<void> load({required int cols, required int rws, required int dock}) async {
    columns = cols;
    rows = rws;
    dockSlots = dock;
    try {
      final sp = await SharedPreferences.getInstance();
      var raw = sp.getString(_kItems);
      var fraw = sp.getString(_kFolders);
      var migrating = false;
      if (raw == null && sp.getString(_kV2Items) != null) {
        raw = sp.getString(_kV2Items);
        fraw = sp.getString(_kV2Folders);
        migrating = true;
      }
      if (raw != null) {
        final list = jsonDecode(raw) as List<dynamic>;
        _items = list.map((e) => HomeItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      }
      if (fraw != null) {
        final m = Map<String, dynamic>.from(jsonDecode(fraw) as Map);
        m.forEach((k, v) {
          _folders[k] = (v as List<dynamic>).map((e) {
            final s = e.toString();
            return migrating && s.startsWith('app_') ? s.substring(4) : s;
          }).toList();
        });
      }
      minPages = sp.getInt('exclipse.home.minpages') ?? 1;
      final known = sp.getStringList(_kKnown);
      if (known != null) _known = known.toSet();
    } catch (_) {
      _items = <HomeItem>[];
    }
    ready = true;
    notifyListeners();
  }

  void _save() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () async {
      try {
        final sp = await SharedPreferences.getInstance();
        await sp.setString(_kItems, jsonEncode(_items.map((e) => e.toJson()).toList()));
        await sp.setString(_kFolders, jsonEncode(_folders));
        await sp.setStringList(_kKnown, _known.toList());
        await sp.setInt('exclipse.home.minpages', minPages);
      } catch (_) {}
    });
  }

  // ───────────── app sync ─────────────
  /// Reconcile with the installed (and not hidden) apps. Never wipes the layout if the list is empty.
  void syncApps(List<LauncherApp> apps, {required bool addNew}) {
    if (apps.isEmpty) return;
    final pkgs = apps.map((a) => a.packageName).toSet();
    var changed = false;

    final before = _items.length;
    _items.removeWhere((i) => i.type == HomeItemType.app && !pkgs.contains(i.packageName));
    if (_items.length != before) changed = true;
    for (final id in _folders.keys.toList()) {
      final list = _folders[id]!;
      final n = list.length;
      list.removeWhere((p) => !pkgs.contains(p));
      if (list.length != n) changed = true;
    }
    _dissolveSmallFolders();

    final onHome = <String>{
      for (final i in _items)
        if (i.type == HomeItemType.app) i.packageName!,
      for (final l in _folders.values) ...l,
    };

    if (_items.isEmpty && _known.isEmpty) {
      _seed(apps);
      changed = true;
    } else if (addNew) {
      for (final a in apps) {
        if (_known.contains(a.packageName) || onHome.contains(a.packageName)) continue;
        _items.add(HomeItem(id: 'app_${a.packageName}', type: HomeItemType.app, page: 0, x: 0, y: 99, packageName: a.packageName));
        changed = true;
      }
    }
    _known = <String>{..._known, ...pkgs};
    if (changed) {
      _items = _arranged(_items) ?? _items;
      _compactPages();
      _save();
    }
    notifyListeners();
  }

  void _seed(List<LauncherApp> apps) {
    final used = <String>{};
    String? find(List<String> keys) {
      for (final k in keys) {
        for (final a in apps) {
          if (used.contains(a.packageName)) continue;
          if (a.packageName.toLowerCase().contains(k)) return a.packageName;
        }
      }
      return null;
    }

    final dock = <String>[];
    for (final group in <List<String>>[
      <String>['dialer', 'phone', 'call'],
      <String>['messag', 'sms', 'mms'],
      <String>['chrome', 'browser', 'firefox', 'brave', 'opera'],
      <String>['camera'],
    ]) {
      final f = find(group);
      if (f != null) {
        dock.add(f);
        used.add(f);
      }
    }
    for (final a in apps) {
      if (dock.length >= dockSlots) break;
      if (used.add(a.packageName)) dock.add(a.packageName);
    }
    var x = 0;
    for (final p in dock.take(dockSlots)) {
      _items.add(HomeItem(id: 'app_$p', type: HomeItemType.app, page: HomeItem.dockPage, x: x++, y: 0, packageName: p));
    }
    var n = 0;
    for (final a in apps) {
      if (used.contains(a.packageName)) continue;
      if (n >= columns * (rows - 2)) break;
      _items.add(HomeItem(id: 'app_${a.packageName}', type: HomeItemType.app, page: 0, x: 0, y: 99, packageName: a.packageName));
      used.add(a.packageName);
      n++;
    }
    _items = _arranged(_items) ?? _items;
  }

  // ───────────── arrangement ─────────────
  List<List<int>> _freeCells(int page, List<HomeItem> fixed) {
    final cells = <List<int>>[];
    if (page == HomeItem.dockPage) {
      for (var x = 0; x < dockSlots; x++) {
        cells.add(<int>[x, 0]);
      }
      return cells;
    }
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        var covered = false;
        for (final f in fixed) {
          if (x >= f.x && x < f.x + f.width && y >= f.y && y < f.y + f.height) {
            covered = true;
            break;
          }
        }
        if (!covered) cells.add(<int>[x, y]);
      }
    }
    return cells;
  }

  /// Re-flows [items]. If [moveId] is given it is inserted on [toPage] at flow index [toIndex].
  /// Returns null if the result cannot fit (dock overflow).
  List<HomeItem>? _arranged(List<HomeItem> items, {String? moveId, int? toPage, int? toIndex, HomeItem? movedFixed}) {
    HomeItem? moving;
    final rest = <HomeItem>[];
    for (final i in items) {
      if (moveId != null && i.id == moveId) {
        moving = i;
      } else {
        rest.add(i);
      }
    }
    if (moving != null && toPage != null) {
      moving = movedFixed ?? moving.copyWith(page: toPage);
    }
    final all = <HomeItem>[...rest, if (moving != null) moving];
    final HomeItem? mv = moving;

    var maxPage = 0;
    for (final i in all) {
      if (i.page > maxPage) maxPage = i.page;
    }
    final out = <HomeItem>[];
    var carry = <HomeItem>[];

    List<HomeItem> placePage(int page, {bool isDock = false}) {
      final onPage = all.where((i) => i.page == page).toList();
      final fixed = onPage.where((i) => i.isFixed).toList();
      final flow = onPage.where((i) => !i.isFixed).toList()
        ..sort((a, b) => (a.y * 1000 + a.x).compareTo(b.y * 1000 + b.x));
      if (mv != null && mv.page == page && !mv.isFixed) {
        flow.removeWhere((i) => i.id == mv.id);
        final idx = (toIndex ?? flow.length).clamp(0, flow.length);
        flow.insert(idx, mv);
      }
      if (!isDock) flow.insertAll(0, carry);
      carry = <HomeItem>[];
      final cells = _freeCells(page, fixed);
      final placed = <HomeItem>[...fixed];
      for (var k = 0; k < flow.length; k++) {
        if (k < cells.length) {
          placed.add(flow[k].copyWith(page: page, x: cells[k][0], y: cells[k][1], width: 1, height: 1));
        } else {
          carry.add(flow[k]);
        }
      }
      return placed;
    }

    out.addAll(placePage(HomeItem.dockPage, isDock: true));
    if (carry.isNotEmpty) return null; // dock overflow
    var page = 0;
    while (page <= maxPage || carry.isNotEmpty) {
      out.addAll(placePage(page));
      page++;
      if (page > 40) break;
    }
    return out;
  }

  /// Remove empty pages (except page 0) and renumber.
  void _compactPages() {
    final used = <int>{for (final i in _items) if (i.page >= 0) i.page};
    final sorted = used.toList()..sort();
    final map = <int, int>{};
    var n = 0;
    for (final p in sorted) {
      map[p] = n++;
    }
    _items = _items.map((i) => i.page >= 0 ? i.copyWith(page: map[i.page]) : i).toList();
  }

  // ───────────── editing & dragging ─────────────
  void setEditMode(bool v) {
    if (editMode == v) return;
    editMode = v;
    if (!v) {
      if (dragId != null) cancelDrag();
      _compactPages();
      _save();
    }
    notifyListeners();
  }

  void beginDrag(String id) {
    dragId = id;
    _snapshot = List<HomeItem>.of(_items);
    notifyListeners();
  }

  /// Live preview while dragging. [x],[y] are grid cells on [page] (use dockPage for the dock).
  void previewMove(int page, int x, int y) {
    final id = dragId;
    final snap = _snapshot;
    if (id == null || snap == null) return;
    HomeItem? m;
    for (final i in snap) {
      if (i.id == id) m = i;
    }
    if (m == null) return;
    List<HomeItem>? next;
    if (m.isFixed) {
      if (page == HomeItem.dockPage) return;
      final cx = x.clamp(0, columns - m.width);
      final cy = y.clamp(0, rows - m.height);
      final cand = m.copyWith(page: page, x: cx, y: cy);
      for (final o in snap) {
        if (o.id == id || !o.isFixed || o.page != page) continue;
        if (cand.x < o.x + o.width && cand.x + cand.width > o.x && cand.y < o.y + o.height && cand.y + cand.height > o.y) return;
      }
      next = _arranged(snap, moveId: id, toPage: page, movedFixed: cand);
    } else {
      final fixed = snap.where((i) => i.page == page && i.isFixed && i.id != id).toList();
      final cells = _freeCells(page, fixed);
      var idx = cells.length;
      for (var k = 0; k < cells.length; k++) {
        if (cells[k][1] > y || (cells[k][1] == y && cells[k][0] >= x)) {
          idx = k;
          break;
        }
      }
      // index among flow items excluding the moving one is the same as cell index
      next = _arranged(snap, moveId: id, toPage: page, toIndex: idx);
    }
    if (next == null) return;
    _items = next;
    notifyListeners();
  }

  /// Finish the drag. If [folderTarget] is given, merge into / create a folder.
  void drop({String? folderTarget}) {
    final id = dragId;
    if (id == null) return;
    if (folderTarget != null) {
      _snapshot = null;
      dragId = null;
      _mergeIntoFolder(id, folderTarget);
    } else {
      dragId = null;
      _snapshot = null;
      _compactPages();
    }
    _save();
    notifyListeners();
  }

  void cancelDrag() {
    final snap = _snapshot;
    if (snap != null) _items = snap;
    _snapshot = null;
    dragId = null;
    notifyListeners();
  }

  void _mergeIntoFolder(String dragged, String target) {
    final snap = _items;
    HomeItem? a;
    HomeItem? t;
    for (final i in snap) {
      if (i.id == dragged) a = i;
      if (i.id == target) t = i;
    }
    if (a == null || t == null || a.type != HomeItemType.app) return;
    if (t.type == HomeItemType.folder) {
      _folders.putIfAbsent(t.id, () => <String>[]).add(a.packageName!);
      _items = _items.where((i) => i.id != a!.id).toList();
    } else if (t.type == HomeItemType.app) {
      final fid = 'folder_${DateTime.now().microsecondsSinceEpoch}';
      _folders[fid] = <String>[t.packageName!, a.packageName!];
      final folder = HomeItem(id: fid, type: HomeItemType.folder, page: t.page, x: t.x, y: t.y, folderName: 'Folder');
      _items = <HomeItem>[..._items.where((i) => i.id != a!.id && i.id != t!.id), folder];
    }
    _items = _arranged(_items) ?? _items;
    _compactPages();
  }

  /// Which item (other than the dragged one) sits at a cell, for folder hover.
  String? itemAt(int page, int x, int y) {
    for (final i in _items) {
      if (i.page != page || i.id == dragId) continue;
      if (x >= i.x && x < i.x + i.width && y >= i.y && y < i.y + i.height) return i.id;
    }
    return null;
  }

  // ───────────── add / remove ─────────────
  void addWidget(HomeItem item) {
    // place on first page with a free rectangle
    for (var p = 0; p < pageCount + 1; p++) {
      for (var y = 0; y <= rows - item.height; y++) {
        for (var x = 0; x <= columns - item.width; x++) {
          final cand = item.copyWith(page: p, x: x, y: y);
          var ok = true;
          for (final o in _items) {
            if (o.page != p || !o.isFixed) continue;
            if (cand.x < o.x + o.width && cand.x + cand.width > o.x && cand.y < o.y + o.height && cand.y + cand.height > o.y) {
              ok = false;
            }
          }
          if (ok) {
            _items = _arranged(<HomeItem>[..._items, cand]) ?? _items;
            _compactPages();
            _save();
            notifyListeners();
            return;
          }
        }
      }
    }
  }

  void addApp(String pkg) {
    if (_items.any((i) => i.type == HomeItemType.app && i.packageName == pkg)) return;
    _items = _arranged(<HomeItem>[..._items, HomeItem(id: 'app_$pkg', type: HomeItemType.app, page: 0, x: 0, y: 99, packageName: pkg)]) ?? _items;
    _save();
    notifyListeners();
  }

  void remove(String id) {
    _items = _items.where((i) => i.id != id).toList();
    _folders.remove(id);
    _items = _arranged(_items) ?? _items;
    _save();
    notifyListeners();
  }

  void resizeWidget(String id, int w, int h) {
    final i = byId(id);
    if (i == null || !i.isFixed) return;
    final nw = w.clamp(1, columns);
    final nh = h.clamp(1, rows);
    final cand = i.copyWith(width: nw, height: nh, x: i.x.clamp(0, columns - nw), y: i.y.clamp(0, rows - nh));
    for (final o in _items) {
      if (o.id == id || !o.isFixed || o.page != i.page) continue;
      if (cand.x < o.x + o.width && cand.x + cand.width > o.x && cand.y < o.y + o.height && cand.y + cand.height > o.y) return;
    }
    _items = _items.map((e) => e.id == id ? cand : e).toList();
    _items = _arranged(_items) ?? _items;
    _save();
    notifyListeners();
  }

  void updateConfig(String id, Map<String, dynamic> config) {
    _items = _items.map((e) => e.id == id ? e.copyWith(config: config) : e).toList();
    _save();
    notifyListeners();
  }

  // ───────────── folders ─────────────
  void renameFolder(String id, String name) {
    _items = _items.map((e) => e.id == id ? e.copyWith(folderName: name.trim().isEmpty ? 'Folder' : name.trim()) : e).toList();
    _save();
    notifyListeners();
  }

  void removeFromFolder(String folderId, String pkg) {
    final list = _folders[folderId];
    final f = byId(folderId);
    if (list == null || f == null) return;
    list.remove(pkg);
    final app = HomeItem(id: 'app_$pkg', type: HomeItemType.app, page: f.page, x: 0, y: 99, packageName: pkg);
    _items = <HomeItem>[..._items, app];
    _dissolveSmallFolders();
    _items = _arranged(_items) ?? _items;
    _save();
    notifyListeners();
  }

  void _dissolveSmallFolders() {
    for (final id in _folders.keys.toList()) {
      final list = _folders[id]!;
      if (list.length > 1) continue;
      final f = byId(id);
      _folders.remove(id);
      if (f == null) continue;
      _items = _items.where((i) => i.id != id).toList();
      if (list.isNotEmpty) {
        _items.add(HomeItem(id: 'app_${list.first}', type: HomeItemType.app, page: f.page, x: f.x, y: f.y, packageName: list.first));
      }
    }
  }

  // ───────────── grid ─────────────
  void setGrid({int? cols, int? rws, int? dock}) {
    columns = cols ?? columns;
    rows = rws ?? rows;
    dockSlots = dock ?? dockSlots;
    _items = _items.map((i) => (i.isDock && i.x >= dockSlots) ? i.copyWith(page: 0, x: 0, y: 99) : i).toList();
    // fixed items must fit
    _items = _items.map((i) {
      if (!i.isFixed) return i;
      final w = i.width.clamp(1, columns);
      final h = i.height.clamp(1, rows);
      return i.copyWith(width: w, height: h, x: i.x.clamp(0, columns - w), y: i.y.clamp(0, rows - h));
    }).toList();
    _items = _arranged(_items) ?? _items;
    _compactPages();
    _save();
    notifyListeners();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}

/// The single app-wide home layout (the shell and Widget Studio both use it).
final HomeEngine homeEngine = HomeEngine();
