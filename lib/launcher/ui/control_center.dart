import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/haptics.dart';
import '../../core/native.dart';
import '../../core/prefs.dart';
import '../../glass/liquid_glass.dart';
import '../../islands/island_controller.dart';
import '../../islands/notification_hub.dart';
import '../../islands/notification_list.dart';
import '../../settings/settings_ui.dart';

class CcTile {
  const CcTile(this.id, this.label, this.icon, this.w, this.h);
  final String id;
  final String label;
  final IconData icon;
  final int w;
  final double h;
}

/// Every tile the Control Center can show. Order and visibility live in Prefs.ccTiles.
const List<CcTile> kCcTiles = <CcTile>[
  CcTile('wifi', 'Wi-Fi', Icons.wifi_rounded, 1, 1),
  CcTile('bluetooth', 'Bluetooth', Icons.bluetooth_rounded, 1, 1),
  CcTile('airplane', 'Airplane', Icons.airplanemode_active_rounded, 1, 1),
  CcTile('location', 'Location', Icons.location_on_rounded, 1, 1),
  CcTile('torch', 'Light', Icons.flashlight_on_rounded, 1, 1),
  CcTile('dnd', 'Focus', Icons.do_not_disturb_on_rounded, 1, 1),
  CcTile('nfc', 'NFC', Icons.nfc_rounded, 1, 1),
  CcTile('display', 'Display', Icons.brightness_6_rounded, 1, 1),
  CcTile('sound', 'Sound', Icons.graphic_eq_rounded, 1, 1),
  CcTile('brightness', 'Brightness', Icons.wb_sunny_rounded, 2, 1),
  CcTile('volume', 'Volume', Icons.volume_up_rounded, 2, 1),
  CcTile('media', 'Media player', Icons.music_note_rounded, 4, 1.9),
  CcTile('battery', 'Battery', Icons.battery_std_rounded, 2, 1),
  CcTile('notifs', 'Notifications', Icons.notifications_rounded, 2, 1),
  CcTile('glass', 'Glass quality', Icons.blur_on_rounded, 2, 1),
  CcTile('perf', 'Performance mode', Icons.speed_rounded, 2, 1),
  CcTile('lock', 'Lock now', Icons.lock_rounded, 2, 1),
  CcTile('edit', 'Edit home', Icons.edit_rounded, 2, 1),
  CcTile('controls', 'Island controls', Icons.tune_rounded, 2, 1),
];

const List<int> _kSwatches = <int>[0xFF0A84FF, 0xFF30D158, 0xFFFF9F0A, 0xFFFF453A, 0xFFBF5AF2, 0xFFFF375F, 0xFF64D2FF, 0xFFFFFFFF];

/// Control Center. Real actions only: torch, brightness, volume, media session, battery and
/// shortcuts into the system panels (Android does not let a launcher flip Wi-Fi/Bluetooth
/// silently, so those open the system panel). Layout, style and tiles are customisable.
class ControlCenterOverlay extends StatefulWidget {
  const ControlCenterOverlay({
    super.key,
    required this.progress,
    required this.onDrag,
    required this.onDragEnd,
    required this.onClose,
    required this.onSettings,
    required this.onNotifications,
    this.onLock,
    this.onEditHome,
  });
  final Animation<double> progress;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onClose;
  final VoidCallback onSettings;
  final VoidCallback onNotifications;
  final VoidCallback? onLock;
  final VoidCallback? onEditHome;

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
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) => AnimatedBuilder(
        animation: widget.progress,
        builder: (context, _) {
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
          final dim = (p * 255 * Prefs.i.ccDim).round().clamp(0, 255);
          return Stack(fit: StackFit.expand, children: <Widget>[
            GestureDetector(onTap: widget.onClose, child: ColoredBox(color: Colors.black.withAlpha(dim))),
            // Apple-style: the panel grows out of the top-right corner, following the finger
            Opacity(
              opacity: Curves.easeOut.transform((p * 1.4).clamp(0.0, 1.0).toDouble()),
              child: Transform.translate(
                offset: Offset((1 - p) * 26, -(1 - p) * h * .12),
                child: Transform.scale(scale: .34 + .66 * Curves.easeOutCubic.transform(p), alignment: Alignment.topRight, child: _content(context, p)),
              ),
            ),
          ]);
        },
      ),
    );
  }

  // ───────── Apple layout (1:1 with iOS Control Center) ─────────
  static const double _g = 12;

  Color _mod(Prefs pr) => pr.ccStyle == 1 ? const Color(0xF01C1C1E) : const Color(0x8A3B3B40);

  Widget _module(Prefs pr, Widget child, {VoidCallback? onTap, VoidCallback? onLong}) {
    return _Jelly(
      onTap: onTap,
      onLong: onLong,
      child: Container(
        decoration: BoxDecoration(color: _mod(pr), borderRadius: BorderRadius.circular(pr.ccRadius), border: Border.all(color: Colors.white.withAlpha(pr.ccStyle == 2 ? 90 : 22), width: pr.ccStyle == 2 ? 1.3 : 1)),
        child: ClipRRect(borderRadius: BorderRadius.circular(pr.ccRadius), child: child),
      ),
    );
  }

  Widget _circ(IconData ic, bool on, Color accent, double size, VoidCallback t, {Color? onColor}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Haptic.tap();
        t();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? (onColor ?? accent) : const Color(0xB0262628)),
        child: Icon(ic, color: on && onColor == Colors.white ? Colors.black87 : Colors.white, size: size * .46),
      ),
    );
  }

  Widget _vSlider(Prefs pr, IconData ic, double v, ValueChanged<double> on) {
    return LayoutBuilder(builder: (context, c) {
      final h = c.maxHeight;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (g) => on((v - g.delta.dy / h).clamp(0.0, 1.0).toDouble()),
        onTapDown: (g) => on((1 - g.localPosition.dy / h).clamp(0.0, 1.0).toDouble()),
        child: Container(
          decoration: BoxDecoration(color: _mod(pr), borderRadius: BorderRadius.circular(pr.ccRadius), border: Border.all(color: Colors.white.withAlpha(22))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(pr.ccRadius),
            child: Stack(children: <Widget>[
              Positioned.fill(child: Align(alignment: Alignment.bottomCenter, child: FractionallySizedBox(heightFactor: v.clamp(0.0, 1.0).toDouble(), widthFactor: 1, child: const ColoredBox(color: Colors.white)))),
              Positioned(left: 0, right: 0, bottom: 20, child: Icon(ic, color: v > .14 ? const Color(0xFF5A5A5E) : Colors.white70, size: 30)),
            ]),
          ),
        ),
      );
    });
  }

  Widget _enter(double prog, int i, Widget child) {
    final t = (prog * 1.9 - .2 - i * .06).clamp(0.0, 1.0).toDouble();
    final e = Curves.easeOutBack.transform(t);
    return Opacity(
      opacity: Curves.easeOut.transform(t),
      child: Transform.translate(offset: Offset((1 - e) * 26, -(1 - e) * 26), child: Transform.scale(scale: .55 + .45 * e, alignment: Alignment.topRight, child: child)),
    );
  }

  Widget _apple(BuildContext context, double prog, Prefs pr, Color accent) {
    final sw = MediaQuery.sizeOf(context).width - 32;
    final u = (sw - 3 * _g) / 4;
    final big = 2 * u + _g;
    final cs = (big - 20 - 10) / 2;
    final media = ListenableBuilder(
      listenable: NotificationHub.i,
      builder: (context, _) {
        final m = NotificationHub.i.media;
        final has = m != null && m!.title.isNotEmpty;
        return _module(
          pr,
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
            child: !has
                ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[Icon(Icons.music_note_rounded, color: Colors.white54, size: 34), SizedBox(height: 6), Text('Not Playing', style: TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.w600))]))
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    Row(children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: SizedBox(width: 44, height: 44, child: m!.artwork != null ? Image.memory(m!.artwork!, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 132) : const ColoredBox(color: Color(0xFF5B4BFF), child: Icon(Icons.music_note_rounded, color: Colors.white))),
                      ),
                      const Spacer(),
                      const Icon(Icons.graphic_eq_rounded, color: Colors.white70, size: 20),
                    ]),
                    const SizedBox(height: 8),
                    Text(m!.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5)),
                    Text(m!.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                    const Spacer(),
                    ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: m!.progress, minHeight: 4, color: Colors.white, backgroundColor: Colors.white24)),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
                      IconButton(visualDensity: VisualDensity.compact, onPressed: Native.previous, icon: const Icon(Icons.fast_rewind_rounded, color: Colors.white, size: 28)),
                      IconButton(visualDensity: VisualDensity.compact, onPressed: Native.playPause, icon: Icon(m!.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 36)),
                      IconButton(visualDensity: VisualDensity.compact, onPressed: Native.next, icon: const Icon(Icons.fast_forward_rounded, color: Colors.white, size: 28)),
                    ]),
                  ]),
          ),
        );
      },
    );
    Widget one(IconData ic, bool on, VoidCallback t, {Color? onColor}) => SizedBox(
          width: u,
          height: u,
          child: _module(pr, Center(child: Icon(ic, color: on ? (onColor ?? accent) : Colors.white, size: 28)), onTap: () {
            Haptic.tap();
            t();
          }),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: <Widget>[
          _Jelly(onTap: _customise, child: Container(width: 38, height: 38, decoration: BoxDecoration(color: _mod(pr), shape: BoxShape.circle), child: const Icon(Icons.add_rounded, color: Colors.white, size: 22))),
          const Spacer(),
          _Jelly(onTap: widget.onSettings, child: Container(width: 38, height: 38, decoration: BoxDecoration(color: _mod(pr), shape: BoxShape.circle), child: const Icon(Icons.settings_rounded, color: Colors.white, size: 20))),
        ]),
      ),
      SizedBox(
        height: big,
        child: Row(children: <Widget>[
          Expanded(
            child: _enter(
              prog,
              0,
              _module(
                pr,
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
                      _circ(Icons.airplanemode_active_rounded, false, accent, cs, () => Native.openPanel('airplane'), onColor: const Color(0xFFFF9F0A)),
                      _circ(Icons.location_on_rounded, false, accent, cs, () => Native.openPanel('location'), onColor: const Color(0xFF30D158)),
                    ]),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
                      _circ(Icons.wifi_rounded, true, accent, cs, () => Native.openPanel('wifi')),
                      _circ(Icons.bluetooth_rounded, true, accent, cs, () => Native.openPanel('bluetooth')),
                    ]),
                  ]),
                ),
                onLong: () => Native.openPanel('wifi'),
              ),
            ),
          ),
          const SizedBox(width: _g),
          Expanded(child: _enter(prog, 1, media)),
        ]),
      ),
      const SizedBox(height: _g),
      SizedBox(
        height: big,
        child: Row(children: <Widget>[
          Expanded(
            child: _enter(prog, 2, Column(children: <Widget>[
              Row(children: <Widget>[
                one(Icons.lock_rounded, false, () => widget.onLock?.call()),
                const SizedBox(width: _g),
                one(Icons.speed_rounded, pr.perfMode, () => Prefs.i.perfMode = !Prefs.i.perfMode, onColor: const Color(0xFFFFD60A)),
              ]),
              const SizedBox(height: _g),
              SizedBox(
                height: u,
                child: _module(
                  pr,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(children: <Widget>[
                      Container(width: 42, height: 42, decoration: const BoxDecoration(color: Color(0xFF5E5CE6), shape: BoxShape.circle), child: const Icon(Icons.nightlight_round, color: Colors.white, size: 22)),
                      const SizedBox(width: 10),
                      const Expanded(child: Text('Focus', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15))),
                    ]),
                  ),
                  onTap: () {
                    Haptic.tap();
                    Native.openPanel('dnd');
                  },
                ),
              ),
            ])),
          ),
          const SizedBox(width: _g),
          SizedBox(width: u, height: big, child: _enter(prog, 3, _vSlider(pr, Icons.wb_sunny_rounded, brightness, (v) {
            setState(() => brightness = v);
            Native.setBrightness(v);
          }))),
          const SizedBox(width: _g),
          SizedBox(width: u, height: big, child: _enter(prog, 4, _vSlider(pr, volume < .02 ? Icons.volume_off_rounded : Icons.volume_up_rounded, volume, (v) {
            setState(() => volume = v);
            Native.setVolume(v);
          }))),
        ]),
      ),
      const SizedBox(height: _g),
      _enter(
        prog,
        5,
        SizedBox(
          height: u,
          child: Row(children: <Widget>[
            _sq(u, _module(pr, Center(child: Icon(Icons.flashlight_on_rounded, color: torch ? Colors.black87 : Colors.white, size: 28)), onTap: () async {
              Haptic.tap();
              final ok = await Native.setTorch(!torch);
              if (ok && mounted) setState(() => torch = !torch);
            }, onLong: () {
              widget.onClose();
              IslandController.i.showTorch();
            }), on: torch),
            const SizedBox(width: _g),
            _sq(u, _module(pr, const Center(child: Icon(Icons.timer_rounded, color: Colors.white, size: 28)), onTap: () {
              Haptic.tap();
              widget.onClose();
              IslandController.i.showControls();
            })),
            const SizedBox(width: _g),
            _sq(u, _module(pr, const Center(child: Icon(Icons.notifications_rounded, color: Colors.white, size: 28)), onTap: () {
              Haptic.tap();
              widget.onNotifications();
            })),
            const SizedBox(width: _g),
            _sq(u, _module(pr, const Center(child: Icon(Icons.edit_rounded, color: Colors.white, size: 26)), onTap: () {
              Haptic.tap();
              widget.onEditHome?.call();
            })),
          ]),
        ),
      ),
    ]);
  }

  Widget _sq(double u, Widget child, {bool on = false}) => AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        width: u,
        height: u,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(Prefs.i.ccRadius), color: on ? Colors.white : Colors.transparent),
        child: child,
      );

  Widget _content(BuildContext context, double prog) {
    final pr = Prefs.i;
    if (pr.ccApple) {
      return SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragUpdate: (d) => widget.onDrag(d.delta.dy),
          onVerticalDragEnd: (d) => widget.onDragEnd(d.primaryVelocity ?? 0),
          child: Material(
            type: MaterialType.transparency,
            child: Align(
              alignment: Alignment.topCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(width: MediaQuery.sizeOf(context).width - 32, child: Padding(padding: const EdgeInsets.only(top: 14, bottom: 24), child: _apple(context, prog, pr, Color(pr.ccAccent)))),
              ),
            ),
          ),
        ),
      );
    }
    final known = <String>{for (final t in kCcTiles) t.id};
    final ids = pr.ccTiles.where(known.contains).toList();
    final accent = Color(pr.ccAccent);
    final sw = MediaQuery.sizeOf(context).width;
    const gap = 10.0;
    final gridW = sw - 32 - 24;
    final u = (gridW - 3 * gap) / 4;
    final tiles = <Widget>[];
    for (var i = 0; i < ids.length; i++) {
      final def = kCcTiles.firstWhere((t) => t.id == ids[i]);
      final tw = def.w * u + (def.w - 1) * gap;
      final th = def.h * u * pr.ccScale;
      final t = (prog * 1.9 - .25 - i * .04).clamp(0.0, 1.0).toDouble();
      final e = Curves.easeOutBack.transform(t);
      tiles.add(Opacity(
        opacity: Curves.easeOut.transform(t),
        child: Transform.translate(
          offset: Offset((1 - e) * 30, -(1 - e) * 30),
          child: Transform.scale(scale: .5 + .5 * e, alignment: Alignment.topRight, child: SizedBox(width: tw, height: th, child: _tile(def, tw, th, accent, pr))),
        ),
      ));
    }
    return SafeArea(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: (d) => widget.onDrag(d.delta.dy),
        onVerticalDragEnd: (d) => widget.onDragEnd(d.primaryVelocity ?? 0),
        child: Material(
          type: MaterialType.transparency,
          child: Align(
            alignment: Alignment.topCenter,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: sw - 32,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                    Row(children: <Widget>[
                      const Padding(padding: EdgeInsets.only(left: 6), child: Text('Control Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800))),
                      const Spacer(),
                      _round(Icons.dashboard_customize_rounded, _customise),
                      const SizedBox(width: 8),
                      _round(Icons.settings_rounded, widget.onSettings),
                    ]),
                    const SizedBox(height: 12),
                    _panel(
                      pr,
                      ids.isEmpty
                          ? const Padding(padding: EdgeInsets.all(30), child: Text('No tiles. Tap the customise button to add some.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 14)))
                          : Wrap(spacing: gap, runSpacing: gap, children: tiles),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(Prefs pr, Widget child) {
    final r = pr.ccRadius + 10;
    final inner = Padding(padding: const EdgeInsets.all(12), child: child);
    switch (pr.ccStyle) {
      case 1:
        return Container(decoration: BoxDecoration(color: const Color(0xF01C1C1E), borderRadius: BorderRadius.circular(r)), child: inner);
      case 2:
        return Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(r), border: Border.all(color: Colors.white38, width: 1.4)), child: inner);
      default:
        return LiquidGlass(radius: r, level: GlassLevel.sheet, shadow: true, tint: Colors.black.withAlpha(40), child: inner);
    }
  }

  Widget _round(IconData i, VoidCallback t) => _Jelly(
        onTap: t,
        child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white.withAlpha(36), shape: BoxShape.circle), child: Icon(i, color: Colors.white, size: 20)),
      );

  // ───────── tiles ─────────
  Widget _tile(CcTile d, double w, double h, Color accent, Prefs pr) {
    switch (d.id) {
      case 'wifi':
        return _small(d, pr, accent, false, () => Native.openPanel('wifi'));
      case 'bluetooth':
        return _small(d, pr, accent, false, () => Native.openPanel('bluetooth'));
      case 'airplane':
        return _small(d, pr, accent, false, () => Native.openPanel('airplane'));
      case 'location':
        return _small(d, pr, accent, false, () => Native.openPanel('location'));
      case 'dnd':
        return _small(d, pr, accent, false, () => Native.openPanel('dnd'));
      case 'nfc':
        return _small(d, pr, accent, false, () => Native.openPanel('nfc'));
      case 'display':
        return _small(d, pr, accent, false, () => Native.openPanel('display'));
      case 'sound':
        return _small(d, pr, accent, false, () => Native.openPanel('sound'));
      case 'torch':
        return _small(d, pr, accent, torch, () async {
          final ok = await Native.setTorch(!torch);
          if (ok && mounted) setState(() => torch = !torch);
        }, onLong: () {
          widget.onClose();
          IslandController.i.showTorch();
        });
      case 'brightness':
        return _bar(d, pr, accent, brightness, (v) {
          setState(() => brightness = v);
          Native.setBrightness(v);
        });
      case 'volume':
        return _bar(d, pr, accent, volume, (v) {
          setState(() => volume = v);
          Native.setVolume(v);
        });
      case 'media':
        return _media(pr);
      case 'battery':
        return _battery(d, pr, accent);
      case 'notifs':
        return _wide(d, pr, accent, false, 'Notifications', 'Open the list', widget.onNotifications);
      case 'glass':
        return _wide(d, pr, accent, false, 'Glass quality', Prefs.i.effectiveTier.name, () {
          Prefs.i.glassTier = GlassTier.values[(Prefs.i.glassTier.index + 1) % 3];
          Haptic.tap();
        });
      case 'perf':
        return _wide(d, pr, accent, pr.perfMode, 'Performance', pr.perfMode ? 'On' : 'Off', () {
          Prefs.i.perfMode = !Prefs.i.perfMode;
          Haptic.tap();
        });
      case 'lock':
        return _wide(d, pr, accent, false, 'Lock now', 'Show lock screen', () {
          widget.onLock?.call();
        });
      case 'edit':
        return _wide(d, pr, accent, false, 'Edit home', 'Move icons and widgets', () {
          widget.onEditHome?.call();
        });
      case 'controls':
        return _wide(d, pr, accent, false, 'Island controls', 'Timer, recorder, cards', () {
          widget.onClose();
          IslandController.i.showControls();
        });
    }
    return const SizedBox.shrink();
  }

  Color _fill(Prefs pr, bool on, Color accent) => on ? accent : Colors.white.withAlpha(pr.ccStyle == 2 ? 14 : 30);

  Widget _shell(Prefs pr, bool on, Color accent, Widget child, {VoidCallback? onTap, VoidCallback? onLong}) {
    return _Jelly(
      onTap: onTap == null
          ? null
          : () {
              Haptic.tap();
              onTap();
            },
      onLong: onLong == null
          ? null
          : () {
              Haptic.medium();
              onLong();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: _fill(pr, on, accent),
          borderRadius: BorderRadius.circular(pr.ccRadius),
          border: pr.ccStyle == 2 ? Border.all(color: on ? accent : Colors.white38, width: 1.3) : null,
          boxShadow: on ? <BoxShadow>[BoxShadow(color: accent.withAlpha(90), blurRadius: 14)] : null,
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(pr.ccRadius), child: child),
      ),
    );
  }

  Widget _small(CcTile d, Prefs pr, Color accent, bool on, VoidCallback t, {VoidCallback? onLong}) {
    return _shell(
      pr,
      on,
      accent,
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Icon(d.icon, color: Colors.white, size: 26),
          const SizedBox(height: 4),
          Text(d.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600)),
        ]),
      ),
      onTap: t,
      onLong: onLong ?? () => Native.openPanel(d.id == 'torch' ? 'display' : d.id),
    );
  }

  Widget _wide(CcTile d, Prefs pr, Color accent, bool on, String title, String sub, VoidCallback t) {
    return _shell(
      pr,
      on,
      accent,
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(children: <Widget>[
          Icon(d.icon, color: Colors.white, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withAlpha(170), fontSize: 11)),
            ]),
          ),
        ]),
      ),
      onTap: t,
    );
  }

  Widget _bar(CcTile d, Prefs pr, Color accent, double v, ValueChanged<double> on) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (g) => on((v + g.delta.dx / w).clamp(0.0, 1.0).toDouble()),
        onTapDown: (g) => on((g.localPosition.dx / w).clamp(0.0, 1.0).toDouble()),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(pr.ccStyle == 2 ? 14 : 30),
            borderRadius: BorderRadius.circular(pr.ccRadius),
            border: pr.ccStyle == 2 ? Border.all(color: Colors.white38, width: 1.3) : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(pr.ccRadius),
            child: Stack(children: <Widget>[
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(widthFactor: v.clamp(0.0, 1.0).toDouble(), heightFactor: 1, child: ColoredBox(color: Colors.white.withAlpha(225))),
                ),
              ),
              Positioned(left: 16, top: 0, bottom: 0, child: Icon(d.icon, color: v > .12 ? Colors.black87 : Colors.white, size: 26)),
              Positioned(right: 14, top: 0, bottom: 0, child: Center(child: Text('${(v * 100).round()}%', style: TextStyle(color: v > .85 ? Colors.black87 : Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)))),
            ]),
          ),
        ),
      );
    });
  }

  Widget _media(Prefs pr) {
    return _shell(
      pr,
      false,
      Colors.white,
      ListenableBuilder(
        listenable: NotificationHub.i,
        builder: (context, _) {
          final m = NotificationHub.i.media;
          final has = m != null && m.title.isNotEmpty;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(has ? m!.title : 'Not playing', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
              Text(has ? m!.artist : 'Allow notification access to see media', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
              const Spacer(),
              if (has) ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: m!.progress, minHeight: 4, color: Colors.white, backgroundColor: Colors.white24)),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: <Widget>[
                IconButton(onPressed: Native.previous, icon: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 30)),
                IconButton(onPressed: Native.playPause, icon: Icon(m?.playing == true ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, color: Colors.white, size: 44)),
                IconButton(onPressed: Native.next, icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 30)),
              ]),
            ]),
          );
        },
      ),
    );
  }

  Widget _battery(CcTile d, Prefs pr, Color accent) {
    return _shell(
      pr,
      false,
      accent,
      ListenableBuilder(
        listenable: NotificationHub.i,
        builder: (context, _) {
          final b = NotificationHub.i.battery;
          final chg = b?.charging == true;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: <Widget>[
              Icon(chg ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded, color: chg ? const Color(0xFF34C759) : Colors.white, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(b == null ? '—' : '${b.level}%', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
                  Text(chg ? 'Charging' : 'Battery', style: TextStyle(color: Colors.white.withAlpha(170), fontSize: 11)),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }

  void _customise() {
    Haptic.tap();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => const _CustomiseSheet(),
    );
  }
}

/// Squash on touch, wobble back on release.
class _Jelly extends StatefulWidget {
  const _Jelly({required this.child, this.onTap, this.onLong});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLong;
  @override
  State<_Jelly> createState() => _JellyState();
}

class _JellyState extends State<_Jelly> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLong,
      child: TweenAnimationBuilder<Offset>(
        // Apple modules swell slightly under the finger and spring back
        tween: Tween<Offset>(end: _down ? const Offset(1.07, 1.07) : const Offset(1, 1)),
        duration: Duration(milliseconds: _down ? 160 : 520),
        curve: _down ? Curves.easeOutCubic : Curves.elasticOut,
        builder: (context, s, c) => Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(s.dx, s.dy, 1), child: c),
        child: widget.child,
      ),
    );
  }
}

class _CustomiseSheet extends StatelessWidget {
  const _CustomiseSheet();

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData.dark(useMaterial3: true),
      child: ListenableBuilder(
        listenable: Prefs.i,
        builder: (context, _) {
          final p = Prefs.i;
          final known = <String>{for (final t in kCcTiles) t.id};
          final ids = p.ccTiles.where(known.contains).toList();
          final hidden = kCcTiles.where((t) => !ids.contains(t.id)).toList();
          CcTile def(String id) => kCcTiles.firstWhere((t) => t.id == id);
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .86),
              child: ListView(padding: const EdgeInsets.fromLTRB(4, 12, 4, 16), children: <Widget>[
                Center(child: Container(width: 38, height: 5, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3)))),
                const Padding(padding: EdgeInsets.fromLTRB(18, 14, 18, 2), child: Text('Customise Control Center', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800))),
                const Padding(padding: EdgeInsets.fromLTRB(18, 0, 18, 8), child: Text('Long-press a row and drag to reorder. Tap the minus to hide a tile.', style: TextStyle(color: Colors.white60, fontSize: 12.5))),
                SettingsSwitch(title: 'Apple layout', subtitle: 'The exact iOS Control Center arrangement. Turn off to arrange your own tiles.', value: p.ccApple, onChanged: (v) => p.ccApple = v),
                SettingsChoice<int>(title: 'Style', value: p.ccStyle, options: const <int, String>{0: 'Glass', 1: 'Solid', 2: 'Outline'}, onChanged: (v) => p.ccStyle = v),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
                    const Text('Accent', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                    for (final c in _kSwatches)
                      GestureDetector(
                        onTap: () => p.ccAccent = c,
                        child: Container(width: 32, height: 32, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: p.ccAccent == c ? Colors.white : Colors.white24, width: p.ccAccent == c ? 3 : 1))),
                      ),
                  ]),
                ),
                SettingsSlider(title: 'Corner roundness', value: p.ccRadius, min: 8, max: 40, display: '${p.ccRadius.round()}', onChanged: (v) => p.ccRadius = v),
                SettingsSlider(title: 'Tile height', value: p.ccScale, min: .7, max: 1.3, display: '${(p.ccScale * 100).round()}%', onChanged: (v) => p.ccScale = v),
                SettingsSlider(title: 'Background dim', value: p.ccDim, min: 0, max: 1, display: '${(p.ccDim * 100).round()}%', onChanged: (v) => p.ccDim = v),
                const Padding(padding: EdgeInsets.fromLTRB(18, 14, 18, 4), child: Text('SHOWN', style: TextStyle(color: Colors.white54, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1))),
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  onReorder: (a, b) {
                    if (b > a) b--;
                    final l = List<String>.of(ids);
                    final x = l.removeAt(a);
                    l.insert(b, x);
                    p.ccTiles = l;
                    Haptic.tap();
                  },
                  children: <Widget>[
                    for (final id in ids)
                      ListTile(
                        key: ValueKey<String>(id),
                        dense: true,
                        leading: Icon(def(id).icon, color: Color(p.ccAccent)),
                        title: Text(def(id).label),
                        subtitle: Text(def(id).w == 1 ? 'Small' : (def(id).w == 2 ? 'Wide' : 'Full width'), style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
                        trailing: IconButton(
                          icon: const Icon(Icons.remove_circle_rounded, color: Color(0xFFFF453A)),
                          onPressed: () {
                            Haptic.tap();
                            p.ccTiles = ids.where((x) => x != id).toList();
                          },
                        ),
                      ),
                  ],
                ),
                if (hidden.isNotEmpty) ...<Widget>[
                  const Padding(padding: EdgeInsets.fromLTRB(18, 12, 18, 6), child: Text('HIDDEN. TAP TO ADD', style: TextStyle(color: Colors.white54, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                      for (final t in hidden)
                        ActionChip(
                          avatar: Icon(t.icon, size: 18, color: Colors.white),
                          label: Text(t.label),
                          onPressed: () {
                            Haptic.tap();
                            p.ccTiles = <String>[...ids, t.id];
                          },
                        ),
                    ]),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                  child: OutlinedButton(
                    onPressed: () {
                      p.ccTiles = List<String>.of(kCcDefaultTiles);
                      p.ccStyle = 0;
                      p.ccAccent = 0xFF0A84FF;
                      p.ccRadius = 28;
                      p.ccScale = 1;
                      p.ccDim = .5;
                    },
                    child: const Text('Reset to default'),
                  ),
                ),
              ]),
            ),
          );
        },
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
