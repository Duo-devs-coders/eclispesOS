import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/native.dart';
import '../../glass/liquid_glass.dart';
import 'app_drawer.dart' show AppRectCallback;
import 'app_icon.dart';
import 'rect_util.dart';

/// Folder opens from its icon into a centered glass card with an editable name.
class FolderOverlay extends StatefulWidget {
  const FolderOverlay({
    super.key,
    required this.name,
    required this.apps,
    required this.anchor,
    required this.onClose,
    required this.onRename,
    required this.onLaunch,
    required this.onMenu,
  });

  final String name;
  final List<LauncherApp> apps;
  final Rect anchor;
  final VoidCallback onClose;
  final ValueChanged<String> onRename;
  final AppRectCallback onLaunch;
  final AppRectCallback onMenu;

  @override
  State<FolderOverlay> createState() => _FolderOverlayState();
}

class _FolderOverlayState extends State<FolderOverlay> {
  late final TextEditingController _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _close() {
    widget.onRename(_name.text);
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = math.min(size.width - 40, 340.0);
    final rows = (widget.apps.length / 3).ceil().clamp(1, 3);
    final h = 96.0 + rows * 100.0;
    final center = Offset(size.width / 2, size.height * .42);
    final from = widget.anchor.center;
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: <Widget>[
        Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close, child: ColoredBox(color: Colors.black.withAlpha(110)))),
        Positioned(
          left: center.dx - w / 2,
          top: center.dy - h / 2,
          width: w,
          height: h,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutBack,
            builder: (context, v, child) {
              final dx = (from.dx - center.dx) * (1 - v);
              final dy = (from.dy - center.dy) * (1 - v);
              return Opacity(
                opacity: v.clamp(0.0, 1.0).toDouble(),
                child: Transform.translate(offset: Offset(dx, dy), child: Transform.scale(scale: .25 + .75 * v, child: child)),
              );
            },
            child: LiquidGlass(
              radius: 40,
              level: GlassLevel.hero,
              shadow: true,
              child: Column(children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                  child: TextField(
                    controller: _name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700),
                    cursorColor: Colors.white,
                    decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true, hintText: 'Folder name', hintStyle: TextStyle(color: Colors.white38)),
                    onSubmitted: (_) => _close(),
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                    physics: const BouncingScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisExtent: 100),
                    itemCount: widget.apps.length,
                    itemBuilder: (context, i) {
                      final a = widget.apps[i];
                      return Builder(
                        builder: (context) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onLaunch(a, globalRectOf(context)),
                          onLongPress: () => widget.onMenu(a, globalRectOf(context)),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                            AppIcon(app: a, size: 58),
                            const SizedBox(height: 6),
                            Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
