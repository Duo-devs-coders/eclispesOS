import 'package:flutter/material.dart';
import '../../core/haptics.dart';
import '../../core/prefs.dart';
import '../../glass/liquid_glass.dart';

/// Long-press menu for empty home screen space: tidy tiles + grouped cards.
class HomeMenu extends StatelessWidget {
  const HomeMenu({
    super.key,
    required this.page,
    required this.pageCount,
    required this.onClose,
    required this.onWidgets,
    required this.onWallpaper,
    required this.onEdit,
    required this.onLock,
    required this.onDefault,
    required this.onSettings,
    required this.onAddPage,
    required this.onRemovePage,
  });

  final int page;
  final int pageCount;
  final VoidCallback onClose;
  final VoidCallback onWidgets;
  final VoidCallback onWallpaper;
  final VoidCallback onEdit;
  final VoidCallback onLock;
  final VoidCallback onDefault;
  final VoidCallback onSettings;
  final VoidCallback onAddPage;
  final VoidCallback onRemovePage;

  @override
  Widget build(BuildContext context) {
    final p = Prefs.i;
    Widget tile(IconData icon, String label, List<Color> grad, VoidCallback f) => Expanded(
          child: _Press(
            onTap: () {
              Haptic.tap();
              onClose();
              f();
            },
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: grad), boxShadow: <BoxShadow>[BoxShadow(color: grad.last.withAlpha(90), blurRadius: 12, offset: const Offset(0, 5))]),
                child: Icon(icon, color: Colors.white, size: 26),
              ),
              const SizedBox(height: 7),
              Text(label, maxLines: 1, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        );

    Widget card(String title, Widget child) => Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
          decoration: BoxDecoration(color: Colors.white.withAlpha(22), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white.withAlpha(26))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(title.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: Colors.white.withAlpha(150))),
            const SizedBox(height: 9),
            child,
          ]),
        );

    Widget round(IconData icon, VoidCallback f, {bool enabled = true}) => _Press(
          onTap: enabled
              ? () {
                  Haptic.tap();
                  f();
                }
              : null,
          child: Container(width: 36, height: 36, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(enabled ? 40 : 14)), child: Icon(icon, size: 20, color: Colors.white.withAlpha(enabled ? 255 : 90))),
        );

    Widget stepper(String label, int v, int lo, int hi, ValueChanged<int> set) => Expanded(
          child: Row(children: <Widget>[
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
            round(Icons.remove_rounded, () => set((v - 1).clamp(lo, hi)), enabled: v > lo),
            SizedBox(width: 30, child: Center(child: Text('$v', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)))),
            round(Icons.add_rounded, () => set((v + 1).clamp(lo, hi)), enabled: v < hi),
          ]),
        );

    Widget shapeChip(IconShape s, double radiusFrac, String name) {
      final sel = p.iconShape == s;
      return Expanded(
        child: _Press(
          onTap: () {
            Haptic.tap();
            p.iconShape = s;
          },
          child: Column(children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              width: sel ? 46 : 40,
              height: sel ? 46 : 40,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(sel ? 230 : 90),
                borderRadius: BorderRadius.circular((sel ? 46 : 40) * radiusFrac),
                boxShadow: sel ? <BoxShadow>[BoxShadow(color: Colors.white.withAlpha(90), blurRadius: 12)] : null,
              ),
            ),
            const SizedBox(height: 5),
            Text(name, style: TextStyle(fontSize: 11, fontWeight: sel ? FontWeight.w800 : FontWeight.w500)),
          ]),
        ),
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Opacity(opacity: t.clamp(0.0, 1.0).toDouble(), child: Transform.translate(offset: Offset(0, 26 * (1 - t)), child: Transform.scale(scale: .92 + .08 * t, alignment: Alignment.bottomCenter, child: child))),
      child: LiquidGlass(
        radius: 34,
        level: GlassLevel.hero,
        shadow: true,
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, decoration: TextDecoration.none),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Container(width: 38, height: 5, decoration: BoxDecoration(color: Colors.white.withAlpha(90), borderRadius: BorderRadius.circular(3))),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                const Expanded(child: Text('Home screen', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -.2))),
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.white.withAlpha(34), borderRadius: BorderRadius.circular(12)), child: Text('Page ${page + 1} / $pageCount', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
              ]),
              const SizedBox(height: 14),
              Row(children: <Widget>[
                tile(Icons.widgets_rounded, 'Widgets', const <Color>[Color(0xFF64B5FF), Color(0xFF0A84FF)], onWidgets),
                tile(Icons.wallpaper_rounded, 'Wallpaper', const <Color>[Color(0xFFC59BFF), Color(0xFF7D5BFF)], onWallpaper),
                tile(Icons.edit_rounded, 'Edit', const <Color>[Color(0xFFFFB86B), Color(0xFFFF8A1F)], onEdit),
              ]),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                tile(Icons.lock_rounded, 'Lock', const <Color>[Color(0xFFFF8A80), Color(0xFFFF453A)], onLock),
                tile(Icons.home_rounded, 'Default', const <Color>[Color(0xFF7CFFB2), Color(0xFF30C46A)], onDefault),
                tile(Icons.tune_rounded, 'Settings', const <Color>[Color(0xFFB0B7C3), Color(0xFF6B7280)], onSettings),
              ]),
              card(
                'Pages',
                Row(children: <Widget>[
                  Expanded(
                    child: Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
                      for (var i = 0; i < pageCount; i++) AnimatedContainer(duration: const Duration(milliseconds: 220), width: i == page ? 22 : 9, height: 9, decoration: BoxDecoration(color: Colors.white.withAlpha(i == page ? 240 : 80), borderRadius: BorderRadius.circular(5))),
                    ]),
                  ),
                  round(Icons.remove_rounded, onRemovePage, enabled: pageCount > 1),
                  const SizedBox(width: 8),
                  round(Icons.add_rounded, onAddPage),
                ]),
              ),
              card(
                'Grid',
                Row(children: <Widget>[
                  stepper('Columns', p.columns, 3, 6, (v) => p.columns = v),
                  const SizedBox(width: 16),
                  stepper('Rows', p.rows, 4, 8, (v) => p.rows = v),
                ]),
              ),
              card(
                'Icon shape',
                Row(children: <Widget>[
                  shapeChip(IconShape.squircle, .36, 'Squircle'),
                  shapeChip(IconShape.rounded, .22, 'Rounded'),
                  shapeChip(IconShape.circle, .5, 'Circle'),
                  shapeChip(IconShape.square, .08, 'Square'),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Jelly press: squashes on touch and wobbles back.
class _Press extends StatefulWidget {
  const _Press({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: TweenAnimationBuilder<Offset>(
        tween: Tween<Offset>(end: _down ? const Offset(.88, 1.06) : const Offset(1, 1)),
        duration: Duration(milliseconds: _down ? 90 : 450),
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        builder: (context, s, c) => Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(s.dx, s.dy, 1), child: c),
        child: widget.child,
      ),
    );
  }
}
