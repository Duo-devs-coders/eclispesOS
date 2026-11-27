import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class NativeWidgetView extends StatelessWidget {
  const NativeWidgetView({super.key, required this.widgetId});
  final int widgetId;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: AndroidView(
        viewType: 'exclipseos/appwidget',
        creationParams: <String, dynamic>{'widgetId': widgetId},
        creationParamsCodec: const StandardMessageCodec(),
      ),
    );
  }
}
