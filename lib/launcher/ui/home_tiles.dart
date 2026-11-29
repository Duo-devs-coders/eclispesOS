import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';
import 'app_icon.dart';
import 'rect_util.dart';

double iconSizeFor(Size cell) {
  final s = math.min(cell.width * .78, cell.height * (Prefs.i.showLabels ? .64 : .8));
  return (s * Prefs.i.iconScale).clamp(36.0, 78.0).toDouble();
}

const List<Shadow> _labelShadow = <Shadow>[Shadow(blurRadius: 6, color: Color(0xAA000000), offset: Offset(0, 1))];

/// Wraps a tile with the edit-mode jiggle and the remove badge.
class JiggleBox extends StatelessWidget {
  const JiggleBox({super.key, required this.child, required this.editing, required this.animation, required this.phase, this.onRemove});
  final Widget child;
  final bool editing;
  final Animation<double> animation;
  final double phase;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    if (!editing) return child;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, c) {
        final a = math.sin((animation.value + phase) * math.pi * 2) * (Prefs.i.iconJiggle ? .016 : 0);
        return Transform.rotate(angle: a, child: c);
      },
      child: Stack(clipBehavior: Clip.none, children: <Widget>[
        Positioned.fill(child: child),
        if (onRemove != null)
          Positioned(
            left: 2,
            top: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(color: const Color(0xFF3A3A3C), shape: BoxShape.circle, border: Border.all(color: Colors.white24)),
                child: const Icon(Icons.remove_rounded, size: 16, color: Colors.white),
              ),
            ),
          ),
      ]),
    );
  }
}

class HomeAppTile extends StatefulWidget {
  const HomeAppTile({
    super.key,
    required this.app,
    required this.cell,
    required this.editing,
    required this.onTap,
    required this.onLongPress,
    this.highlight = false,
    this.showLabel = true,
  });

  final LauncherApp app;
  final Size cell;
  final bool editing;
  final bool highlight;
  final bool showLabel;
  final void Function(Rect iconRect) onTap;
  final void Function(Rect iconRect, Offset global) onLongPress;

  @override
  State<HomeAppTile> createState() => _HomeAppTileState();
}

class _HomeAppTileState extends State<HomeAppTile> {
  bool _down = false;
  final GlobalKey _iconKey = GlobalKey();

  Rect _iconRect() {
    final c = _iconKey.currentContext;
    return c == null ? Rect.zero : globalRectOf(c);
  }

  @override
  Widget build(BuildContext context) {
    final size = iconSizeFor(widget.cell);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        setState(() => _down = false);
        if (!widget.editing) widget.onTap(_iconRect());
      },
      onLongPressStart: (d) {
        setState(() => _down = false);
        widget.onLongPress(_iconRect(), d.globalPosition);
      },
      child: TweenAnimationBuilder<Offset>(
        tween: Tween<Offset>(end: widget.highlight ? const Offset(1.18, 1.18) : (_down ? const Offset(.86, .93) : const Offset(1, 1))),
        duration: Duration(milliseconds: _down ? 100 : (widget.highlight ? 260 : 520)),
        curve: _down ? Curves.easeOut : (widget.highlight ? Curves.easeOutBack : Curves.elasticOut),
        builder: (context, sc, c) => Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(sc.dx, sc.dy, 1), child: c),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
          Container(
            key: _iconKey,
            decoration: widget.highlight ? BoxDecoration(borderRadius: BorderRadius.circular(size * .3), boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x88FFFFFF), blurRadius: 18)]) : null,
            child: AppIcon(app: widget.app, size: size),
          ),
          if (widget.showLabel) ...<Widget>[
            const SizedBox(height: 5),
            Text(widget.app.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w500, shadows: _labelShadow)),
          ],
        ]),
      ),
    );
  }
}

class FolderTile extends StatefulWidget {
  const FolderTile({super.key, required this.name, required this.apps, required this.cell, required this.editing, required this.onTap, required this.onLongPress, this.highlight = false, this.showLabel = true});
  final String name;
  final List<LauncherApp> apps;
  final Size cell;
  final bool editing;
  final bool highlight;
  final bool showLabel;
  final void Function(Rect iconRect) onTap;
  final void Function(Rect iconRect, Offset global) onLongPress;

  @override
  State<FolderTile> createState() => _FolderTileState();
}

class _FolderTileState extends State<FolderTile> {
  bool _down = false;
  final GlobalKey _key = GlobalKey();

  Rect _rect() {
    final c = _key.currentContext;
    return c == null ? Rect.zero : globalRectOf(c);
  }

  @override
  Widget build(BuildContext context) {
    final size = iconSizeFor(widget.cell);
    final shape = iconShapeBorder(Prefs.i.iconShape, size);
    final mini = size * .245;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        setState(() => _down = false);
        if (!widget.editing) widget.onTap(_rect());
      },
      onLongPressStart: (d) {
        setState(() => _down = false);
        widget.onLongPress(_rect(), d.globalPosition);
      },
      child: AnimatedScale(
        scale: widget.highlight ? 1.18 : (_down ? .88 : 1),
        duration: Duration(milliseconds: _down ? 110 : 260),
        curve: Curves.easeOut,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
          Container(
            key: _key,
            width: size,
            height: size,
            padding: EdgeInsets.all(size * .1),
            decoration: ShapeDecoration(color: Colors.white.withAlpha(widget.highlight ? 90 : 52), shape: shape),
            child: Wrap(
              spacing: size * .04,
              runSpacing: size * .04,
              children: <Widget>[
                for (final a in widget.apps.take(9)) AppIcon(app: a, size: mini, shadow: false),
              ],
            ),
          ),
          if (widget.showLabel) ...<Widget>[
            const SizedBox(height: 5),
            Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w500, shadows: _labelShadow)),
          ],
        ]),
      ),
    );
  }
}
