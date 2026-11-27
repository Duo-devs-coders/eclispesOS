import 'package:flutter/material.dart';
import '../../core/haptics.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';
import '../../glass/liquid_glass.dart';
import '../../islands/notification_hub.dart';
import '../../islands/notification_list.dart';

/// Control Center. Everything here is real: torch, brightness, volume, media session,
/// battery, and shortcuts into the system panels. (Android does not let a launcher flip
/// Wi-Fi/Bluetooth silently, so those open the system panel instead of faking a toggle.)
class ControlCenterOverlay extends StatefulWidget {
  const ControlCenterOverlay({super.key, required this.progress, required this.onDrag, required this.onDragEnd, required this.onClose, required this.onSettings, required this.onNotifications});
  final Animation<double> progress;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onClose;
  final VoidCallback onSettings;
  final VoidCallback onNotifications;

  @override
  State<ControlCenterOverlay> createState() => _ControlCenterOverlayState();
}

class _ControlCenterOverlayState extends State<ControlCenterOverlay> {
  double brightness = .6;
  double volume = .5;
  bool torch = false;
  bool _loaded = false;

  Future<void> _load() async {
    final b = await Native.getBrightness();
    final v = await Native.getVolume();
    if (mounted) {
      setState(() {
        brightness = b;
        volume = v;
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.progress,
      builder: (context, child) {
        final p = widget.progress.value.clamp(0.0, 1.0).toDouble();
        if (p <= .001) {
          _loaded = false;
          return const SizedBox.shrink();
        }
        if (!_loaded) {
          _loaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _load());
        }
        final h = MediaQuery.sizeOf(context).height;
        return Stack(fit: StackFit.expand, children: <Widget>[
          GestureDetector(onTap: widget.onClose, child: ColoredBox(color: Colors.black.withAlpha((p * 130).round()))),
          Transform.translate(
            offset: Offset(0, -(1 - p) * h * .5),
            child: Opacity(opacity: p, child: Transform.scale(scale: .92 + .08 * p, alignment: Alignment.topRight, child: child)),
          ),
        ]);
      },
      child: _content(context),
    );
  }

  Widget _content(BuildContext context) {
    return SafeArea(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: (d) => widget.onDrag(d.delta.dy),
        onVerticalDragEnd: (d) => widget.onDragEnd(d.primaryVelocity ?? 0),
        child: Material(
          type: MaterialType.transparency,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            physics: const NeverScrollableScrollPhysics(),
            children: <Widget>[
              Row(children: <Widget>[
                const Text('Control Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                const Spacer(),
                _round(Icons.settings_rounded, widget.onSettings),
              ]),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Expanded(child: _connectivity()),
                const SizedBox(width: 12),
                Expanded(child: _media()),
              ]),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                Expanded(child: _slider(Icons.brightness_6_rounded, brightness, (v) {
                  setState(() => brightness = v);
                  Native.setBrightness(v);
                })),
                const SizedBox(width: 12),
                Expanded(child: _slider(Icons.volume_up_rounded, volume, (v) {
                  setState(() => volume = v);
                  Native.setVolume(v);
                })),
              ]),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                Expanded(child: _toggle(Icons.flashlight_on_rounded, 'Flashlight', torch, () async {
                  final ok = await Native.setTorch(!torch);
                  if (ok && mounted) setState(() => torch = !torch);
                })),
                const SizedBox(width: 12),
                Expanded(child: _battery()),
              ]),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                Expanded(child: _toggle(Icons.blur_on_rounded, 'Glass: ${Prefs.i.effectiveTier.name}', false, () {
                  final next = GlassTier.values[(Prefs.i.glassTier.index + 1) % 3];
                  Prefs.i.glassTier = next;
                  Haptic.tap();
                  setState(() {});
                })),
                const SizedBox(width: 12),
                Expanded(child: _toggle(Icons.notifications_rounded, 'Notifications', false, widget.onNotifications)),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _round(IconData i, VoidCallback t) => GestureDetector(
        onTap: t,
        child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white.withAlpha(36), shape: BoxShape.circle), child: Icon(i, color: Colors.white, size: 20)),
      );

  Widget _connectivity() {
    Widget b(IconData i, String panel, Color c) => GestureDetector(
          onTap: () {
            Haptic.tap();
            Native.openPanel(panel);
          },
          child: Container(width: 50, height: 50, decoration: BoxDecoration(color: c, shape: BoxShape.circle), child: Icon(i, color: Colors.white, size: 24)),
        );
    return LiquidGlass(
      radius: 30,
      level: GlassLevel.card,
      child: SizedBox(
        height: 150,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
              b(Icons.wifi_rounded, 'wifi', const Color(0xFF0A84FF)),
              b(Icons.bluetooth_rounded, 'bluetooth', const Color(0xFF0A84FF)),
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
              b(Icons.airplanemode_active_rounded, 'airplane', Colors.white24),
              b(Icons.location_on_rounded, 'location', Colors.white24),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _media() {
    return LiquidGlass(
      radius: 30,
      level: GlassLevel.card,
      child: SizedBox(
        height: 150,
        child: ListenableBuilder(
          listenable: NotificationHub.i,
          builder: (context, _) {
            final m = NotificationHub.i.media;
            final has = m != null && m.title.isNotEmpty;
            return Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(has ? m!.title : 'Not playing', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                Text(has ? m!.artist : 'Allow notification access', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                const Spacer(),
                if (has) ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: m!.progress, minHeight: 4, color: Colors.white, backgroundColor: Colors.white24)),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
                  IconButton(onPressed: Native.previous, icon: const Icon(Icons.skip_previous_rounded, color: Colors.white)),
                  IconButton(onPressed: Native.playPause, icon: Icon(m?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 32)),
                  IconButton(onPressed: Native.next, icon: const Icon(Icons.skip_next_rounded, color: Colors.white)),
                ]),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _slider(IconData i, double v, ValueChanged<double> on) {
    return LiquidGlass(
      radius: 30,
      level: GlassLevel.card,
      interactive: true,
      child: SizedBox(
        height: 150,
        child: LayoutBuilder(builder: (context, c) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (d) => on((v - d.delta.dy / c.maxHeight).clamp(0.0, 1.0).toDouble()),
            onTapDown: (d) => on((1 - d.localPosition.dy / c.maxHeight).clamp(0.0, 1.0).toDouble()),
            child: Stack(alignment: Alignment.bottomCenter, children: <Widget>[
              Container(height: c.maxHeight * v, color: Colors.white.withAlpha(210)),
              Positioned(bottom: 14, child: Icon(i, color: v > .15 ? Colors.black87 : Colors.white, size: 26)),
            ]),
          );
        }),
      ),
    );
  }

  Widget _toggle(IconData i, String label, bool on, VoidCallback t) {
    return GestureDetector(
      onTap: t,
      child: LiquidGlass(
        radius: 26,
        level: GlassLevel.card,
        tint: on ? Colors.white.withAlpha(120) : null,
        child: SizedBox(
          height: 74,
          child: Row(children: <Widget>[
            const SizedBox(width: 16),
            Icon(i, color: on ? Colors.black87 : Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: on ? Colors.black87 : Colors.white, fontWeight: FontWeight.w700))),
          ]),
        ),
      ),
    );
  }

  Widget _battery() {
    return LiquidGlass(
      radius: 26,
      level: GlassLevel.card,
      child: SizedBox(
        height: 74,
        child: ListenableBuilder(
          listenable: NotificationHub.i,
          builder: (context, _) {
            final b = NotificationHub.i.battery;
            return Row(children: <Widget>[
              const SizedBox(width: 16),
              Icon(b?.charging == true ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded, color: b?.charging == true ? const Color(0xFF34C759) : Colors.white),
              const SizedBox(width: 10),
              Text(b == null ? '—' : '${b.level}%', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
            ]);
          },
        ),
      ),
    );
  }
}

/// Swipe down from the top-left: your notifications, in a glass sheet.
class NotificationCenterOverlay extends StatelessWidget {
  const NotificationCenterOverlay({super.key, required this.progress, required this.onDrag, required this.onDragEnd, required this.onClose});
  final Animation<double> progress;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final p = progress.value.clamp(0.0, 1.0).toDouble();
        if (p <= .001) return const SizedBox.shrink();
        final h = MediaQuery.sizeOf(context).height;
        return Stack(fit: StackFit.expand, children: <Widget>[
          GestureDetector(onTap: onClose, child: ColoredBox(color: Colors.black.withAlpha((p * 120).round()))),
          Transform.translate(offset: Offset(0, -(1 - p) * h), child: child),
        ]);
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 24),
          child: GestureDetector(
            onVerticalDragUpdate: (d) => onDrag(d.delta.dy),
            onVerticalDragEnd: (d) => onDragEnd(d.primaryVelocity ?? 0),
            child: LiquidGlass(
              radius: 36,
              level: GlassLevel.sheet,
              shadow: true,
              tint: Colors.black.withAlpha(60),
              child: Material(type: MaterialType.transparency, child: NotificationList(onClose: onClose)),
            ),
          ),
        ),
      ),
    );
  }
}
