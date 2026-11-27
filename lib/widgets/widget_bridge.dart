import 'dart:async';
import 'package:flutter/services.dart';
import 'widget_info.dart';

/// Real Android AppWidgetHost bridge (see WidgetBridge.kt).
class WidgetBridge {
  static const _channel = MethodChannel('exclipseos/widgets');
  static Completer<int?>? _pending;
  static bool _installed = false;

  static void install() {
    if (_installed) return;
    _installed = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'widgetPicked') {
        final args = call.arguments;
        final id = args is Map ? (args['widgetId'] as num?)?.toInt() ?? -1 : -1;
        final c = _pending;
        _pending = null;
        if (c != null && !c.isCompleted) c.complete(id >= 0 ? id : null);
      }
    });
  }

  static Future<List<WidgetInfo>> listWidgets() async {
    install();
    try {
      final result = await _channel.invokeMethod<List<dynamic>>('listWidgets');
      final out = <WidgetInfo>[];
      for (final e in result ?? const <dynamic>[]) {
        try {
          out.add(WidgetInfo.fromMap(Map<String, dynamic>.from(e as Map)));
        } catch (_) {}
      }
      return out;
    } catch (_) {
      return const <WidgetInfo>[];
    }
  }

  /// Binds a provider (Android may show its own consent / configuration screens).
  /// Returns the AppWidget id, or null if cancelled.
  static Future<int?> pickWidget(String provider) async {
    install();
    final completer = Completer<int?>();
    _pending = completer;
    try {
      await _channel.invokeMethod<void>('pickWidget', <String, dynamic>{'provider': provider});
    } catch (_) {
      _pending = null;
      return null;
    }
    return completer.future.timeout(const Duration(minutes: 5), onTimeout: () => null);
  }

  static Future<void> deleteWidget(int widgetId) async {
    try {
      await _channel.invokeMethod<void>('deleteWidget', <String, dynamic>{'widgetId': widgetId});
    } catch (_) {}
  }

  static Future<void> configureWidget(int widgetId) async {
    install();
    await _channel.invokeMethod<void>('configureWidget', <String, dynamic>{'widgetId': widgetId});
  }
}
