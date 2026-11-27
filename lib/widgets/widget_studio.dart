import 'package:flutter/material.dart';
import '../launcher/engine/home_engine.dart';
import '../launcher/models/home_item.dart';
import '../launcher/ui/builtin_widgets.dart';
import '../settings/settings_ui.dart';

/// Design a built-in widget with a live preview, then drop it on your home screen.
class WidgetStudio extends StatefulWidget {
  const WidgetStudio({super.key});
  @override
  State<WidgetStudio> createState() => _WidgetStudioState();
}

class _WidgetStudioState extends State<WidgetStudio> {
  String kind = 'clock';
  double radius = 26;
  double tint = .10;
  bool analog = false;

  HomeItem get _preview {
    final s = builtinSize(kind);
    return HomeItem(
      id: 'preview',
      type: HomeItemType.builtin,
      page: 0,
      x: 0,
      y: 0,
      width: s[0],
      height: s[1],
      kind: kind,
      config: <String, dynamic>{'radius': radius, 'tint': tint, 'analog': analog},
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = builtinSize(kind);
    final ratio = s[0] / s[1];
    return SettingsScaffold(
      title: 'Widget Studio',
      children: <Widget>[
        SettingsGroup(children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: SizedBox(
                width: 220,
                child: AspectRatio(
                  aspectRatio: ratio.clamp(.8, 3.2).toDouble(),
                  child: BuiltinWidget(item: _preview, onConfig: (_) {}, onSearch: () {}, preview: true),
                ),
              ),
            ),
          ),
        ]),
        SettingsGroup(title: 'Widget', children: <Widget>[
          SettingsChoice<String>(
            title: 'Type',
            value: kind,
            options: <String, String>{for (final k in kBuiltinKinds) k: builtinLabel(k)},
            onChanged: (v) => setState(() => kind = v),
          ),
          if (kind == 'clock') SettingsSwitch(title: 'Analog face', value: analog, onChanged: (v) => setState(() => analog = v)),
          SettingsSlider(title: 'Corner radius', value: radius, min: 8, max: 42, display: '${radius.round()}', onChanged: (v) => setState(() => radius = v)),
          SettingsSlider(title: 'Glass tint', value: tint, min: 0, max: .5, display: '${(tint * 100).round()}%', onChanged: (v) => setState(() => tint = v)),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: FilledButton.icon(
            onPressed: () {
              final sz = builtinSize(kind);
              homeEngine.addWidget(HomeItem(
                id: 'builtin_${DateTime.now().microsecondsSinceEpoch}',
                type: HomeItemType.builtin,
                page: 0,
                x: 0,
                y: 0,
                width: sz[0].clamp(1, homeEngine.columns),
                height: sz[1],
                kind: kind,
                config: <String, dynamic>{'radius': radius, 'tint': tint, 'analog': analog},
              ));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to your home screen')));
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add to Home Screen'),
          ),
        ),
      ],
    );
  }
}
