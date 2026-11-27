import 'dart:convert';
import 'dart:typed_data';

class WidgetInfo {
  const WidgetInfo({
    required this.id,
    required this.label,
    this.appName = '',
    required this.packageName,
    required this.provider,
    required this.minWidth,
    required this.minHeight,
    required this.resizeMode,
    this.previewBase64,
    this.configureComponent,
  });

  final String id;
  final String label;
  final String appName;
  final String packageName;
  final String provider;
  final int minWidth;
  final int minHeight;
  final int resizeMode;
  final String? previewBase64;
  final String? configureComponent;

  Uint8List? get preview {
    final data = previewBase64;
    if (data == null || data.isEmpty) return null;
    return base64Decode(data);
  }

  factory WidgetInfo.fromMap(Map<String, dynamic> map) => WidgetInfo(
        id: map['id'] as String,
        label: map['label'] as String,
        appName: (map['appName'] as String?) ?? '',
        packageName: map['packageName'] as String,
        provider: map['provider'] as String,
        minWidth: (map['minWidth'] as num).toInt(),
        minHeight: (map['minHeight'] as num).toInt(),
        resizeMode: (map['resizeMode'] as num).toInt(),
        previewBase64: map['previewBase64'] as String?,
        configureComponent: map['configureComponent'] as String?,
      );
}
