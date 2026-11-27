import 'package:flutter/foundation.dart';

enum HomeItemType { app, widget, folder, builtin }

@immutable
class HomeItem {
  const HomeItem({
    required this.id,
    required this.type,
    required this.page,
    required this.x,
    required this.y,
    this.width = 1,
    this.height = 1,
    this.packageName,
    this.widgetId,
    this.folderName,
    this.kind,
    this.config,
  });

  /// Page index of the dock row.
  static const int dockPage = -1;

  final String id;
  final HomeItemType type;
  final int page;
  final int x;
  final int y;
  final int width;
  final int height;
  final String? packageName;
  final int? widgetId;
  final String? folderName;

  /// For [HomeItemType.builtin]: clock, date, battery, media, notes, search.
  final String? kind;
  final Map<String, dynamic>? config;

  bool get isDock => page == dockPage;

  /// Widgets and built-in widgets keep their own rectangle; apps/folders flow.
  bool get isFixed => type == HomeItemType.widget || type == HomeItemType.builtin;

  HomeItem copyWith({
    int? page,
    int? x,
    int? y,
    int? width,
    int? height,
    String? folderName,
    Map<String, dynamic>? config,
  }) =>
      HomeItem(
        id: id,
        type: type,
        page: page ?? this.page,
        x: x ?? this.x,
        y: y ?? this.y,
        width: width ?? this.width,
        height: height ?? this.height,
        packageName: packageName,
        widgetId: widgetId,
        folderName: folderName ?? this.folderName,
        kind: kind,
        config: config ?? this.config,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type.name,
        'page': page,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'packageName': packageName,
        'widgetId': widgetId,
        'folderName': folderName,
        'kind': kind,
        'config': config,
      };

  static HomeItem fromJson(Map<String, dynamic> m) => HomeItem(
        id: m['id'] as String,
        type: HomeItemType.values.firstWhere((e) => e.name == m['type'], orElse: () => HomeItemType.app),
        page: (m['page'] as num).toInt(),
        x: (m['x'] as num).toInt(),
        y: (m['y'] as num).toInt(),
        width: (m['width'] as num?)?.toInt() ?? 1,
        height: (m['height'] as num?)?.toInt() ?? 1,
        packageName: m['packageName'] as String?,
        widgetId: (m['widgetId'] as num?)?.toInt(),
        folderName: m['folderName'] as String?,
        kind: m['kind'] as String?,
        config: m['config'] is Map ? Map<String, dynamic>.from(m['config'] as Map) : null,
      );
}
