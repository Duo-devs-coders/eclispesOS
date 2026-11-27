import 'package:flutter/material.dart';
import '../launcher/ui/builtin_widgets.dart';
import 'widget_bridge.dart';
import 'widget_info.dart';

/// Add-widget sheet: ExclipseOS widgets (built in) and every Android widget installed.
class WidgetPicker extends StatefulWidget {
  const WidgetPicker({super.key, required this.onBuiltin, required this.onNative, required this.onClose});
  final ValueChanged<String> onBuiltin;
  final void Function(int widgetId, WidgetInfo info) onNative;
  final VoidCallback onClose;

  @override
  State<WidgetPicker> createState() => _WidgetPickerState();
}

class _WidgetPickerState extends State<WidgetPicker> {
  List<WidgetInfo> widgets = const <WidgetInfo>[];
  bool loading = true;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetBridge.install();
    WidgetBridge.listWidgets().then((l) {
      if (mounted) {
        setState(() {
          widgets = l;
          loading = false;
        });
      }
    });
  }

  IconData _icon(String k) {
    switch (k) {
      case 'clock':
        return Icons.access_time_rounded;
      case 'date':
        return Icons.calendar_today_rounded;
      case 'battery':
        return Icons.battery_charging_full_rounded;
      case 'media':
        return Icons.music_note_rounded;
      case 'notes':
        return Icons.sticky_note_2_rounded;
      default:
        return Icons.search_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withAlpha(150),
      child: SafeArea(
        child: Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(children: <Widget>[
              IconButton(onPressed: widget.onClose, icon: const Icon(Icons.close_rounded, color: Colors.white)),
              const Text('Add widget', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<int>(
              segments: const <ButtonSegment<int>>[
                ButtonSegment<int>(value: 0, label: Text('ExclipseOS'), icon: Icon(Icons.auto_awesome_rounded)),
                ButtonSegment<int>(value: 1, label: Text('Apps'), icon: Icon(Icons.widgets_rounded)),
              ],
              selected: <int>{tab},
              onSelectionChanged: (s) => setState(() => tab = s.first),
            ),
          ),
          Expanded(child: tab == 0 ? _builtin() : _native()),
        ]),
      ),
    );
  }

  Widget _builtin() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      physics: const BouncingScrollPhysics(),
      children: <Widget>[
        for (final k in kBuiltinKinds)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              tileColor: Colors.white.withAlpha(22),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              leading: Icon(_icon(k), color: Colors.white),
              title: Text(builtinLabel(k), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              subtitle: Text('${builtinSize(k)[0]} × ${builtinSize(k)[1]}', style: const TextStyle(color: Colors.white60)),
              trailing: const Icon(Icons.add_circle_outline_rounded, color: Colors.white),
              onTap: () => widget.onBuiltin(k),
            ),
          ),
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('Fine-tune style in Settings › Widget Studio.', style: TextStyle(color: Colors.white54)),
        ),
      ],
    );
  }

  Widget _native() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (widgets.isEmpty) {
      return const Center(child: Text('No Android widgets found on this device.', style: TextStyle(color: Colors.white70)));
    }
    final groups = <String, List<WidgetInfo>>{};
    for (final w in widgets) {
      groups.putIfAbsent(w.appName.isEmpty ? w.packageName : w.appName, () => <WidgetInfo>[]).add(w);
    }
    final names = groups.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      physics: const BouncingScrollPhysics(),
      children: <Widget>[
        for (final n in names) ...<Widget>[
          Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 6), child: Text(n, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700))),
          for (final w in groups[n]!)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () async {
                  final id = await WidgetBridge.pickWidget(w.provider);
                  if (id != null) widget.onNative(id, w);
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(22), borderRadius: BorderRadius.circular(20)),
                  child: Row(children: <Widget>[
                    SizedBox(
                      width: 120,
                      height: 70,
                      child: w.preview == null ? const Icon(Icons.widgets_rounded, color: Colors.white54) : Image.memory(w.preview!, fit: BoxFit.contain),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                        Text(w.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        Text('${(w.minWidth / 70).ceil().clamp(1, 4)} × ${(w.minHeight / 70).ceil().clamp(1, 6)}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      ]),
                    ),
                    const Icon(Icons.add_circle_outline_rounded, color: Colors.white),
                  ]),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
