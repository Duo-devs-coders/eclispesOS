import 'package:flutter/material.dart';
import '../../core/native.dart';
import '../../glass/liquid_glass.dart';
import 'app_icon.dart';

class MenuAction {
  const MenuAction(this.label, this.icon, this.onTap, {this.destructive = false});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool destructive;
}

class QuickMenuData {
  const QuickMenuData({required this.app, required this.anchor, required this.actions});
  final LauncherApp app;
  final Rect anchor;
  final List<MenuAction> actions;
}

/// Long-press menu: icon lifts out, a glass card pops open next to it.
class QuickMenuOverlay extends StatelessWidget {
  const QuickMenuOverlay({super.key, required this.data, required this.onClose});
  final QuickMenuData data;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    const w = 236.0;
    final h = data.actions.length * 52.0 + 8;
    final below = data.anchor.bottom + 12 + h < size.height - 24;
    final top = below ? data.anchor.bottom + 12 : data.anchor.top - 12 - h;
    final left = (data.anchor.center.dx - w / 2).clamp(14.0, size.width - w - 14);
    final alignX = ((data.anchor.center.dx - left) / w) * 2 - 1;
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: <Widget>[
        Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onClose, child: ColoredBox(color: Colors.black.withAlpha(90)))),
        Positioned(
          left: data.anchor.left,
          top: data.anchor.top,
          width: data.anchor.width,
          height: data.anchor.height,
          child: IgnorePointer(child: FittedBox(child: AppIcon(app: data.app, size: 58))),
        ),
        Positioned(
          left: left,
          top: top,
          width: w,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: .6, end: 1),
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutBack,
            builder: (context, v, child) => Opacity(
              opacity: ((v - .6) / .4).clamp(0.0, 1.0).toDouble(),
              child: Transform.scale(scale: v, alignment: Alignment(alignX, below ? -1 : 1), child: child),
            ),
            child: LiquidGlass(
              radius: 24,
              level: GlassLevel.hero,
              shadow: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  for (final a in data.actions)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        onClose();
                        a.onTap();
                      },
                      child: SizedBox(
                        height: 52,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Row(children: <Widget>[
                            Expanded(child: Text(a.label, style: TextStyle(color: a.destructive ? const Color(0xFFFF6A5E) : Colors.white, fontSize: 16, fontWeight: FontWeight.w500))),
                            Icon(a.icon, size: 20, color: a.destructive ? const Color(0xFFFF6A5E) : Colors.white),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
