import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../core/native.dart';

/// paused / resumed / home events from the native activity.
class LauncherLifecycle extends ChangeNotifier {
  StreamSubscription<String>? _sub;
  final StreamController<String> _events = StreamController<String>.broadcast();
  Stream<String> get events => _events.stream;

  void start() {
    _sub ??= Native.lifecycle.listen((e) => _events.add(e));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _events.close();
    super.dispose();
  }
}
