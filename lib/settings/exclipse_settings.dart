import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import '../core/spring.dart';
import '../glass/liquid_glass.dart';
import '../islands/island_controller.dart';
import '../security/security.dart';
import '../theme/exclipse_theme.dart';
import '../vault/vault_screen.dart';
import '../widgets/widget_studio.dart';
import 'lock_settings.dart';
import 'settings_ui.dart';

enum _Tab { look, glass, home, islands, system }

class ExclipseSettingsPage extends StatefulWidget {
  const ExclipseSettingsPage({super.key, required this.apps});
  final List<LauncherApp> apps;

  @override
  State<ExclipseSettingsPage> createState() => _ExclipseSettingsPageState();
}

class _ExclipseSettingsPageState extends State<ExclipseSettingsPage> {
  _Tab _tab = _Tab.look;

  static const Map<_Tab, (IconData, String)> _meta = <_Tab, (IconData, String)>{
    _Tab.look: (Icons.palette_rounded, 'Look'),
    _Tab.glass: (Icons.blur_on_rounded, 'Glass'),
    _Tab.home: (Icons.grid_view_rounded, 'Home'),
    _Tab.islands: (Icons.horizontal_rule_rounded, 'Islands'),
    _Tab.system: (Icons.tune_rounded, 'System'),
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) {
        final titles = <_Tab, String>{_Tab.look: 'Appearance', _Tab.glass: 'Liquid Glass', _Tab.home: 'Home & Motion', _Tab.islands: 'Islands', _Tab.system: 'System'};
        final List<Widget> content = switch (_tab) {
          _Tab.look => _look(),
          _Tab.glass => _glass(),
          _Tab.home => _home(),
          _Tab.islands => _islands(),
          _Tab.system => _system(),
        };
        return SettingsScaffold(
          title: titles[_tab]!,
          bottomPad: 120,
          bottom: Center(child: _GlassNav(tabs: _Tab.values, meta: _meta, index: _tab.index, onSelect: (i) => setState(() => _tab = _Tab.values[i]))),
          children: <Widget>[
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, .03), end: Offset.zero).animate(a), child: child)),
              child: Column(key: ValueKey<_Tab>(_tab), crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
            ),
          ],
        );
      },
    );
  }

  // ───────────────────────── Look ─────────────────────────
  List<Widget> _look() {
    final p = Prefs.i;
    return <Widget>[
      SettingsGroup(children: <Widget>[
        SettingsTile(title: 'Lock screen', subtitle: 'Glass clock, widgets, fingerprint, 7 unlock animations', icon: Icons.lock_clock_rounded, iconColor: const Color(0xFF5E5CE6), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LockSettingsPage(apps: widget.apps)))),
      ]),
      SettingsGroup(title: 'Theme', children: <Widget>[
        SettingsChoice<ExclipseThemeMode>(
          title: 'Style',
          value: p.theme,
          options: const <ExclipseThemeMode, String>{ExclipseThemeMode.eclipse: 'Eclipse', ExclipseThemeMode.midnight: 'Midnight', ExclipseThemeMode.amoled: 'AMOLED', ExclipseThemeMode.solar: 'Solar', ExclipseThemeMode.frost: 'Frost'},
          onChanged: (v) => p.theme = v,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            const Text('Accent', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 10, children: <Widget>[
              for (final c in const <int>[0xFF8FA8FF, 0xFF7CFFB2, 0xFFFF7AA8, 0xFFFFB86B, 0xFFB38CFF, 0xFF5EE7FF, 0xFFFFE066, 0xFFFF6A5E])
                GestureDetector(
                  onTap: () {
                    Haptic.tap();
                    p.accent = c;
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: p.accent == c ? Colors.white : Colors.transparent, width: 2.5)),
                    child: p.accent == c ? const Icon(Icons.check_rounded, size: 18, color: Colors.black87) : null,
                  ),
                ),
            ]),
          ]),
        ),
      ]),
      SettingsGroup(title: 'Wallpaper', children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
            for (final k in const <WallpaperKind>[WallpaperKind.eclipse, WallpaperKind.aurora, WallpaperKind.dusk, WallpaperKind.ocean, WallpaperKind.ember, WallpaperKind.mono])
              GestureDetector(
                onTap: () {
                  Haptic.tap();
                  p.wallpaper = k;
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 62,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: ExclipseTheme.wallpaperColors(k).take(3).toList()),
                    border: Border.all(color: p.wallpaper == k ? Colors.white : Colors.white24, width: p.wallpaper == k ? 2.5 : .8),
                  ),
                ),
              ),
          ]),
        ),
        SettingsTile(
          title: 'Choose a photo',
          subtitle: p.wallpaper == WallpaperKind.image ? 'Using your photo' : 'Pick any image from your device',
          icon: Icons.photo_library_rounded,
          iconColor: const Color(0xFF34C759),
          onTap: () async {
            final path = await Native.pickImage();
            if (path != null) {
              p.wallpaperPath = path;
              p.wallpaper = WallpaperKind.image;
            }
          },
        ),
        SettingsTile(
          title: 'Use system wallpaper',
          subtitle: 'Mirror your current Android wallpaper',
          icon: Icons.wallpaper_rounded,
          iconColor: const Color(0xFFFF9F0A),
          onTap: () => p.wallpaper = WallpaperKind.system,
        ),
        SettingsSlider(title: 'Dim', value: p.wallpaperDim, min: 0, max: .7, display: '${(p.wallpaperDim * 100).round()}%', onChanged: (v) => p.wallpaperDim = v),
        SettingsSwitch(title: 'Parallax', subtitle: 'Wallpaper drifts as you swipe pages', value: p.parallax, onChanged: (v) => p.parallax = v),
        SettingsSwitch(title: 'Performance mode', subtitle: 'Lightweight glass and no background animation. Smoothest on slower phones', value: p.perfMode, onChanged: (v) => p.perfMode = v),
        SettingsSwitch(title: 'Living wallpaper', subtitle: 'Slow ambient motion on gradient wallpapers', value: p.animatedWallpaper, onChanged: (v) => p.animatedWallpaper = v),
      ]),
      SettingsGroup(title: 'Icons', children: <Widget>[
        SettingsChoice<IconShape>(
          title: 'Icon shape',
          value: p.iconShape,
          options: const <IconShape, String>{IconShape.squircle: 'Squircle', IconShape.rounded: 'Rounded', IconShape.circle: 'Circle', IconShape.square: 'Square'},
          onChanged: (v) => p.iconShape = v,
        ),
        SettingsSlider(title: 'Icon size', value: p.iconScale, min: .7, max: 1.25, display: '${(p.iconScale * 100).round()}%', onChanged: (v) => p.iconScale = v),
        SettingsSwitch(title: 'App labels', value: p.showLabels, onChanged: (v) => p.showLabels = v),
      ]),
    ];
  }

  // ───────────────────────── Glass ─────────────────────────
  Future<void> _setTier(GlassTier t) async {
    final p = Prefs.i;
    if (t == p.glassTier) return;
    if (t.index > p.glassTier.index) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: const Color(0xFF1C1C20),
          title: Row(children: <Widget>[const Icon(Icons.speed_rounded, color: Color(0xFFFFC857)), const SizedBox(width: 10), Text(t == GlassTier.ultra ? 'Ultra glass' : 'Medium glass')]),
          content: Text(
            t == GlassTier.ultra
                ? 'Ultra renders real refraction, chromatic dispersion and flowing distortion on the GPU every frame. It looks incredible but can lower your frame rate, heat the phone and drain battery faster. ExclipseOS steps down automatically if it sees slow frames.'
                : 'Medium renders real lens refraction and highlights on the GPU. It can use noticeably more GPU and battery than Light on slower phones. ExclipseOS steps down automatically if it sees slow frames.',
            style: const TextStyle(height: 1.4),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enable')),
          ],
        ),
      );
      if (ok != true) return;
    }
    p.glassTier = t;
  }

  List<Widget> _glass() {
    final p = Prefs.i;
    final supported = GlassEngine.shaderSupported;
    return <Widget>[
      _GlassPreview(),
      SettingsGroup(
        title: 'Quality tier',
        footer: supported ? 'Higher tiers look better and cost more performance. Drag the glass above to feel the refraction.' : 'Your device is not using the Impeller renderer, so Medium and Ultra fall back to frosted glass.',
        children: <Widget>[
          for (final t in GlassTier.values)
            _TierTile(
              tier: t,
              selected: p.glassTier == t,
              onTap: () => _setTier(t),
            ),
          SettingsSwitch(title: 'Adaptive quality', subtitle: 'Step down automatically when frames get slow', icon: Icons.auto_graph_rounded, iconColor: const Color(0xFF34C759), value: p.glassAdaptive, onChanged: (v) => p.glassAdaptive = v),
        ],
      ),
      SettingsGroup(title: 'Presets', children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            for (final n in const <String>['default', 'clear', 'frosted', 'crystal', 'smoky'])
              ActionChip(
                backgroundColor: Colors.white.withAlpha(26),
                side: BorderSide(color: Colors.white.withAlpha(40)),
                label: Text(n[0].toUpperCase() + n.substring(1), style: const TextStyle(color: Colors.white)),
                onPressed: () {
                  Haptic.tap();
                  p.applyGlassPreset(n);
                },
              ),
          ]),
        ),
      ]),
      SettingsGroup(title: 'Lens', children: <Widget>[
        SettingsSlider(title: 'Refraction', value: p.glassRefraction, min: 0, max: 1.2, onChanged: (v) => p.glassRefraction = v),
        SettingsSlider(title: 'Edge thickness', value: p.glassBezel, min: 4, max: 40, display: '${p.glassBezel.round()} dp', onChanged: (v) => p.glassBezel = v),
        SettingsSlider(title: 'Lens curvature', value: p.glassCurve, min: 0, max: 1, onChanged: (v) => p.glassCurve = v),
        SettingsSlider(title: 'Centre magnify', value: p.glassMagnify, min: 0, max: 1, onChanged: (v) => p.glassMagnify = v),
        SettingsSlider(title: 'Depth shading', value: p.glassShade, min: 0, max: 1, onChanged: (v) => p.glassShade = v),
        SettingsSlider(title: 'Chromatic dispersion', value: p.glassDispersion, min: 0, max: 1, onChanged: (v) => p.glassDispersion = v),
        SettingsSlider(title: 'Flow distortion', value: p.glassFlow, min: 0, max: 1, onChanged: (v) => p.glassFlow = v),
        SettingsSwitch(title: 'Touch lens', subtitle: 'Glass bulges under your finger', value: p.glassTouchLens, onChanged: (v) => p.glassTouchLens = v),
      ]),
      SettingsGroup(title: 'Light & material', children: <Widget>[
        SettingsSlider(title: 'Specular highlight', value: p.glassSpecular, min: 0, max: 1.5, onChanged: (v) => p.glassSpecular = v),
        SettingsSlider(title: 'Light direction', value: p.glassLightAngle, min: 0, max: math.pi * 2, display: '${(p.glassLightAngle * 180 / math.pi).round()}°', onChanged: (v) => p.glassLightAngle = v),
        SettingsSlider(title: 'Frost blur', value: p.glassBlur, min: 0, max: 24, display: p.glassBlur.toStringAsFixed(1), onChanged: (v) => p.glassBlur = v),
        SettingsSlider(title: 'Tint strength', value: p.glassTint, min: 0, max: .6, display: '${(p.glassTint * 100).round()}%', onChanged: (v) => p.glassTint = v),
        SettingsSlider(title: 'Saturation', value: p.glassSaturation, min: .6, max: 2, onChanged: (v) => p.glassSaturation = v),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
            const Text('Tint colour', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            for (final c in const <int>[0xFFFFFFFF, 0xFFBFE3FF, 0xFFFFC9DC, 0xFFFFE2A8, 0xFFD2C2FF, 0xFF101218])
              GestureDetector(
                onTap: () => p.glassTintColor = c,
                child: Container(width: 30, height: 30, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: p.glassTintColor == c ? kSettingsAccent : Colors.white30, width: p.glassTintColor == c ? 3 : 1))),
              ),
          ]),
        ),
      ]),
    ];
  }

  // ───────────────────────── Home & motion ─────────────────────────
  List<Widget> _home() {
    final p = Prefs.i;
    return <Widget>[
      SettingsGroup(title: 'Grid', children: <Widget>[
        SettingsSlider(title: 'Columns', value: p.columns.toDouble(), min: 3, max: 6, divisions: 3, display: '${p.columns}', onChanged: (v) => p.columns = v.round()),
        SettingsSlider(title: 'Rows', value: p.rows.toDouble(), min: 4, max: 8, divisions: 4, display: '${p.rows}', onChanged: (v) => p.rows = v.round()),
        SettingsSlider(title: 'Dock slots', value: p.dockSlots.toDouble(), min: 3, max: 6, divisions: 3, display: '${p.dockSlots}', onChanged: (v) => p.dockSlots = v.round()),
        SettingsSwitch(title: 'Glass dock', value: p.dockGlass, onChanged: (v) => p.dockGlass = v),
        SettingsSwitch(title: 'Add new apps to Home', subtitle: 'Place newly installed apps automatically', value: p.addNewApps, onChanged: (v) => p.addNewApps = v),
        SettingsSwitch(title: 'Lock layout', subtitle: 'Prevent moving or removing icons', value: p.lockLayout, onChanged: (v) => p.lockLayout = v),
      ]),
      SettingsGroup(title: 'App open animation', children: <Widget>[
        const _OpenPreview(),
        SettingsChoice<AppOpenStyle>(
          title: 'Style',
          value: p.openStyle,
          options: const <AppOpenStyle, String>{AppOpenStyle.zoom: 'Zoom', AppOpenStyle.bloom: 'Bloom', AppOpenStyle.rise: 'Rise', AppOpenStyle.fade: 'Fade', AppOpenStyle.system: 'System', AppOpenStyle.none: 'None'},
          onChanged: (v) => p.openStyle = v,
        ),
        SettingsSlider(title: 'Speed', value: p.openSpeed, min: .5, max: 2, display: '${p.openSpeed.toStringAsFixed(1)}×', onChanged: (v) => p.openSpeed = v),
        SettingsSlider(title: 'Bounce', value: p.openBounce, min: 0, max: 1, display: '${(p.openBounce * 100).round()}%', onChanged: (v) => p.openBounce = v),
        SettingsSlider(title: 'Corner radius', value: p.openCorner, min: 0, max: 60, display: '${p.openCorner.round()}', onChanged: (v) => p.openCorner = v),
        SettingsSwitch(title: 'Close animation', subtitle: 'Shrink back into the icon when you return', value: p.closeAnimation, onChanged: (v) => p.closeAnimation = v),
      ]),
      SettingsGroup(title: 'Motion', children: <Widget>[
        SettingsChoice<AnimationIntensity>(
          title: 'Animation level',
          value: p.motion,
          options: const <AnimationIntensity, String>{AnimationIntensity.full: 'Full', AnimationIntensity.balanced: 'Balanced', AnimationIntensity.minimal: 'Minimal', AnimationIntensity.off: 'Off'},
          onChanged: (v) => p.motion = v,
        ),
        SettingsSwitch(title: 'Icon jiggle', value: p.iconJiggle, onChanged: (v) => p.iconJiggle = v),
        SettingsSwitch(title: 'Depth blur', subtitle: 'Blur and shrink Home behind drawers and panels', value: p.depthBlur, onChanged: (v) => p.depthBlur = v),
        SettingsSwitch(title: 'Haptics', value: p.haptics, onChanged: (v) => p.haptics = v),
      ]),
      SettingsGroup(title: 'Gestures', footer: 'Swipe down from the top-left for notifications, top-right for Control Center.', children: <Widget>[
        SettingsSwitch(title: 'Swipe up for App Drawer', value: p.gDrawer, onChanged: (v) => p.gDrawer = v),
        SettingsSwitch(title: 'Swipe down for Search', value: p.gSearch, onChanged: (v) => p.gSearch = v),
        SettingsSwitch(title: 'Control Center (top right)', value: p.gControl, onChanged: (v) => p.gControl = v),
        SettingsSwitch(title: 'Notification Center (top left)', value: p.gNotif, onChanged: (v) => p.gNotif = v),
      ]),
    ];
  }

  // ───────────────────────── Islands ─────────────────────────
  List<Widget> _islands() {
    final p = Prefs.i;
    return <Widget>[
      SettingsGroup(title: 'Island style', children: <Widget>[
        _IslandCard(style: IslandStyle.dynamicIsland, title: 'Dynamic Island', subtitle: 'iPhone-style pill. Two alerts at once, with a liquid bubble for the second.', selected: p.island == IslandStyle.dynamicIsland, onTap: () => p.island = IslandStyle.dynamicIsland),
        _IslandCard(style: IslandStyle.peel, title: 'Peel', subtitle: 'A glass pin on the edge that peels open for notifications. Tap to open the panel.', selected: p.island == IslandStyle.peel, onTap: () => p.island = IslandStyle.peel),
        _IslandCard(style: IslandStyle.corona, title: 'Corona', subtitle: 'An eclipse ring around your camera with orbiting activity and a falling glass droplet.', selected: p.island == IslandStyle.corona, onTap: () => p.island = IslandStyle.corona),
        _IslandCard(style: IslandStyle.off, title: 'Off', subtitle: 'No island.', selected: p.island == IslandStyle.off, onTap: () => p.island = IslandStyle.off),
      ]),
      SettingsGroup(
        title: 'Try it',
        footer: 'Islands show inside the launcher. Real notifications need Notification Access (System tab).',
        children: <Widget>[
          SettingsTile(title: 'Send one notification', icon: Icons.notifications_active_rounded, iconColor: const Color(0xFFFF9F0A), onTap: () => IslandController.i.demo(count: 1)),
          SettingsTile(title: 'Preview island controls', subtitle: 'Stopwatch, voice recorder and shortcuts', icon: Icons.tune_rounded, iconColor: const Color(0xFF0A84FF), onTap: () => IslandController.i.showControls()),
          SettingsTile(title: 'Preview brightness card', icon: Icons.wb_sunny_rounded, iconColor: const Color(0xFFFFD60A), onTap: () => IslandController.i.showBrightness()),
          SettingsTile(title: 'Preview volume card', icon: Icons.volume_up_rounded, iconColor: const Color(0xFF0A84FF), onTap: () => IslandController.i.showVolume()),
          SettingsTile(title: 'Preview flashlight card', icon: Icons.flashlight_on_rounded, iconColor: const Color(0xFFFF9F0A), onTap: () => IslandController.i.showTorch()),
          SettingsTile(title: 'Send three (stack preview)', subtitle: 'Tap the island, then swipe down on it to fan the stack', icon: Icons.filter_3_rounded, iconColor: const Color(0xFFBF5AF2), onTap: () => IslandController.i.demo(count: 3)),
          SettingsTile(title: 'Send two at once', subtitle: 'Shows the second one as a floating bubble', icon: Icons.filter_2_rounded, iconColor: const Color(0xFFFF453A), onTap: () => IslandController.i.demo(count: 2)),
          SettingsTile(title: 'Clear island', icon: Icons.clear_all_rounded, iconColor: const Color(0xFF8E8E93), onTap: () => IslandController.i.clearAll()),
        ],
      ),
      SettingsGroup(title: 'Animation', footer: 'Speed and bounce apply to every island. Liquid stretch controls how far the second bubble floats from the main island.', children: <Widget>[
        SettingsChoice<String>(
          title: 'Preset',
          value: _islandPreset(p),
          options: const <String, String>{'smooth': 'Smooth', 'bouncy': 'Bouncy', 'snappy': 'Snappy', 'liquid': 'Liquid', 'custom': 'Custom'},
          onChanged: (v) {
            switch (v) {
              case 'smooth':
                p.islandSpeed = 1;
                p.islandBounce = .5;
                p.islandLiquid = 1;
                break;
              case 'bouncy':
                p.islandSpeed = 1;
                p.islandBounce = .9;
                p.islandLiquid = 1.2;
                break;
              case 'snappy':
                p.islandSpeed = 1.6;
                p.islandBounce = .3;
                p.islandLiquid = .8;
                break;
              case 'liquid':
                p.islandSpeed = .8;
                p.islandBounce = .75;
                p.islandLiquid = 1.5;
                break;
            }
            IslandController.i.demo(count: 2);
          },
        ),
        SettingsSlider(title: 'Speed', value: p.islandSpeed, min: .5, max: 2, display: '${p.islandSpeed.toStringAsFixed(2)}×', onChanged: (v) => p.islandSpeed = v),
        SettingsSlider(title: 'Bounce', value: p.islandBounce, min: 0, max: 1, display: '${(p.islandBounce * 100).round()}%', onChanged: (v) => p.islandBounce = v),
        SettingsSlider(title: 'Liquid stretch', value: p.islandLiquid, min: .5, max: 1.6, display: '${(p.islandLiquid * 100).round()}%', onChanged: (v) => p.islandLiquid = v),
      ]),
      SettingsGroup(title: 'Position & size', children: <Widget>[
        SettingsSlider(title: 'Horizontal offset', value: p.islandOffsetX, min: -120, max: 120, display: p.islandOffsetX.round().toString(), onChanged: (v) => p.islandOffsetX = v),
        SettingsSlider(title: 'Vertical offset', value: p.islandOffsetY, min: -10, max: 60, display: p.islandOffsetY.round().toString(), onChanged: (v) => p.islandOffsetY = v),
        SettingsSlider(title: 'Closed island size', value: p.islandClosedScale, min: .7, max: 1.6, display: '${(p.islandClosedScale * 100).round()}%', onChanged: (v) => p.islandClosedScale = v),
        SettingsSlider(title: 'Open island size', value: p.islandOpenScale, min: .7, max: 1.3, display: '${(p.islandOpenScale * 100).round()}%', onChanged: (v) => p.islandOpenScale = v),
        SettingsSlider(title: 'Scale', value: p.islandScale, min: .7, max: 1.3, display: '${(p.islandScale * 100).round()}%', onChanged: (v) => p.islandScale = v),
        SettingsSlider(title: 'Camera cutout size', value: p.cutoutSize, min: 8, max: 34, display: '${p.cutoutSize.round()}', onChanged: (v) => p.cutoutSize = v),
        if (p.island == IslandStyle.peel)
          SettingsChoice<PeelSide>(title: 'Peel side', value: p.peelSide, options: const <PeelSide, String>{PeelSide.left: 'Left', PeelSide.center: 'Centre', PeelSide.right: 'Right'}, onChanged: (v) => p.peelSide = v),
      ]),
      SettingsGroup(title: 'Behaviour', children: <Widget>[
        SettingsSwitch(title: 'Always show idle island', value: p.islandIdle, onChanged: (v) => p.islandIdle = v),
        SettingsSwitch(title: 'Glass island', subtitle: 'Liquid glass instead of solid black', value: p.islandGlass, onChanged: (v) => p.islandGlass = v),
        SettingsSwitch(title: 'Hide notification content', subtitle: 'Show only the app name', value: p.islandHideContent, onChanged: (v) => p.islandHideContent = v),
        SettingsSwitch(title: 'Music activity', value: p.islandMedia, onChanged: (v) => p.islandMedia = v),
        SettingsSwitch(title: 'Charging activity', value: p.islandCharging, onChanged: (v) => p.islandCharging = v),
      ]),
      SettingsGroup(title: 'Island controls', footer: 'Long-press the top-centre of the screen (when no island is showing) to open the control panel. Switch each function on or off here.', children: <Widget>[
        SettingsTile(title: 'Open controls now', icon: Icons.tune_rounded, iconColor: const Color(0xFF0A84FF), onTap: () => IslandController.i.showControls()),
        SettingsSwitch(title: 'Brightness card', subtitle: 'Its own island card, opened from the controls panel', value: p.fnBrightness, onChanged: (v) => p.fnBrightness = v),
        SettingsSwitch(title: 'Volume card', subtitle: 'Its own island card, opened from the controls panel', value: p.fnVolume, onChanged: (v) => p.fnVolume = v),
        SettingsSwitch(title: 'Flashlight card', subtitle: 'Brightness levels on supported phones', value: p.fnTorch, onChanged: (v) => p.fnTorch = v),
        SettingsSwitch(title: 'Voice recorder', subtitle: 'Records to the app\'s Music folder', value: p.fnRecorder, onChanged: (v) => p.fnRecorder = v),
        SettingsSwitch(title: 'Stopwatch', value: p.fnStopwatch, onChanged: (v) => p.fnStopwatch = v),
      ]),
      SettingsGroup(title: 'More', children: <Widget>[
        SettingsSlider(title: 'Alert duration', value: p.islandAlertSeconds, min: 2, max: 10, display: '${p.islandAlertSeconds.toStringAsFixed(1)} s', onChanged: (v) => p.islandAlertSeconds = v),
      ]),
    ];
  }

  String _islandPreset(Prefs p) {
    bool eq(double a, double b) => (a - b).abs() < .01;
    if (eq(p.islandSpeed, 1) && eq(p.islandBounce, .5) && eq(p.islandLiquid, 1)) return 'smooth';
    if (eq(p.islandSpeed, 1) && eq(p.islandBounce, .9) && eq(p.islandLiquid, 1.2)) return 'bouncy';
    if (eq(p.islandSpeed, 1.6) && eq(p.islandBounce, .3) && eq(p.islandLiquid, .8)) return 'snappy';
    if (eq(p.islandSpeed, .8) && eq(p.islandBounce, .75) && eq(p.islandLiquid, 1.5)) return 'liquid';
    return 'custom';
  }

  // ───────────────────────── System ─────────────────────────
  List<Widget> _system() {
    return <Widget>[
      SettingsGroup(title: 'Launcher', children: <Widget>[
        FutureBuilder<bool>(
          future: Native.isDefaultHome(),
          builder: (context, s) => SettingsTile(
            title: 'Default home app',
            subtitle: s.data == true ? 'ExclipseOS is your launcher' : 'Tap to make ExclipseOS your launcher',
            icon: Icons.home_rounded,
            iconColor: const Color(0xFF34C759),
            onTap: Native.openHomeSettings,
          ),
        ),
        FutureBuilder<bool>(
          future: Native.notificationAccess(),
          builder: (context, s) => SettingsTile(
            title: 'Notification access',
            subtitle: s.data == true ? 'On. Islands show your real notifications' : 'Needed for islands, now playing and the notification panel',
            icon: Icons.notifications_rounded,
            iconColor: const Color(0xFFFF9F0A),
            onTap: Native.openNotificationAccess,
          ),
        ),
      ]),
      SettingsGroup(title: 'Privacy', children: <Widget>[
        SettingsTile(
          title: 'Security',
          subtitle: 'App lock, unlock animations, hidden apps',
          icon: Icons.shield_rounded,
          iconColor: const Color(0xFF5E5CE6),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SecuritySettingsScreen(apps: widget.apps))),
        ),
        SettingsTile(title: 'Vault', subtitle: 'PIN-protected private notes', icon: Icons.lock_rounded, iconColor: const Color(0xFFFF453A), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VaultScreen()))),
      ]),
      SettingsGroup(title: 'Widgets', children: <Widget>[
        SettingsTile(title: 'Widget Studio', subtitle: 'Design clock, calendar, battery and more', icon: Icons.widgets_rounded, iconColor: const Color(0xFF32ADE6), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WidgetStudio()))),
      ]),
      SettingsGroup(
        title: 'About',
        footer: 'Wi-Fi, Bluetooth and similar toggles open the system panel because Android does not let launchers flip them silently.',
        children: const <Widget>[
          SettingsTile(title: 'ExclipseOS', subtitle: 'Version 0.9.0. Liquid glass launcher', icon: Icons.brightness_2_rounded, iconColor: Color(0xFFFFB86B)),
        ],
      ),
    ];
  }
}

// ═════════════════════════ components ═════════════════════════

/// Floating liquid-glass tab bar. A glass lens slides (spring + stretch) under the active tab.
class _GlassNav extends StatefulWidget {
  const _GlassNav({required this.tabs, required this.meta, required this.index, required this.onSelect});
  final List<_Tab> tabs;
  final Map<_Tab, (IconData, String)> meta;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  State<_GlassNav> createState() => _GlassNavState();
}

class _GlassNavState extends State<_GlassNav> with SingleTickerProviderStateMixin {
  late final SpringValue _pos = SpringValue(this, widget.index.toDouble());

  @override
  void didUpdateWidget(covariant _GlassNav old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _pos.to(widget.index.toDouble(), stiffness: 260, damping: 19);
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.tabs.length;
    const w = 330.0;
    const h = 66.0;
    final cell = (w - 12) / n;
    return SizedBox(
      width: w,
      height: h,
      child: LiquidGlass(
        radius: 33,
        level: GlassLevel.hero,
        shadow: true,
        child: Stack(children: <Widget>[
          AnimatedBuilder(
            animation: _pos.listenable,
            builder: (context, _) {
              final v = _pos.value;
              final vel = _pos.velocity.abs().clamp(0.0, 6.0).toDouble();
              final stretch = 1 + vel * .07;
              return Positioned(
                left: 6 + v * cell - (stretch - 1) * cell / 2,
                top: 6,
                width: cell * stretch,
                height: h - 12,
                child: LiquidGlass(radius: 27, level: GlassLevel.card, interactive: true, tint: const Color(0x33FFFFFF), child: const SizedBox.expand()),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Row(children: <Widget>[
              for (var i = 0; i < n; i++)
                SizedBox(
                  width: cell,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Haptic.tap();
                      widget.onSelect(i);
                    },
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                      Icon(widget.meta[widget.tabs[i]]!.$1, size: 22, color: i == widget.index ? Colors.white : Colors.white70),
                      const SizedBox(height: 3),
                      Text(widget.meta[widget.tabs[i]]!.$2, style: TextStyle(fontSize: 10.5, fontWeight: i == widget.index ? FontWeight.w700 : FontWeight.w500, color: i == widget.index ? Colors.white : Colors.white70)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A busy backdrop with a draggable live glass lens so every slider has visible effect.
class _GlassPreview extends StatefulWidget {
  @override
  State<_GlassPreview> createState() => _GlassPreviewState();
}

class _GlassPreviewState extends State<_GlassPreview> {
  Offset _c = const Offset(.5, .5);

  @override
  Widget build(BuildContext context) {
    final params = GlassParams.fromPrefs(Prefs.i);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 250,
          child: LayoutBuilder(builder: (context, box) {
            const gw = 190.0, gh = 96.0;
            final left = (_c.dx * box.maxWidth - gw / 2).clamp(0.0, box.maxWidth - gw);
            final top = (_c.dy * box.maxHeight - gh / 2).clamp(0.0, box.maxHeight - gh);
            return GestureDetector(
              onPanUpdate: (d) => setState(() => _c = Offset((_c.dx + d.delta.dx / box.maxWidth).clamp(0.0, 1.0).toDouble(), (_c.dy + d.delta.dy / box.maxHeight).clamp(0.0, 1.0).toDouble())),
              child: Stack(children: <Widget>[
                const Positioned.fill(child: CustomPaint(painter: _PreviewBackdrop())),
                Positioned(
                  left: left,
                  top: top,
                  width: gw,
                  height: gh,
                  child: LiquidGlass(
                    radius: 40,
                    level: GlassLevel.hero,
                    shadow: true,
                    params: params,
                    child: const Center(child: Text('Drag me', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17))),
                  ),
                ),
              ]),
            );
          }),
        ),
      ),
    );
  }
}

class _PreviewBackdrop extends CustomPainter {
  const _PreviewBackdrop();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Color(0xFF1B2A6B), Color(0xFFB0437A), Color(0xFFFF9F5A)]).createShader(Offset.zero & s));
    final line = Paint()
      ..color = Colors.white.withAlpha(210)
      ..strokeWidth = 3;
    for (var x = 0.0; x < s.width; x += 26) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), line..color = Colors.white.withAlpha(x % 52 == 0 ? 200 : 90));
    }
    for (var y = 0.0; y < s.height; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), line..color = Colors.white.withAlpha(y % 52 == 0 ? 160 : 60));
    }
    final dot = Paint();
    const cols = <Color>[Color(0xFFFFE066), Color(0xFF5EE7FF), Color(0xFF7CFFB2), Color(0xFFFF6A9A)];
    for (var i = 0; i < 9; i++) {
      dot.color = cols[i % cols.length];
      canvas.drawCircle(Offset(s.width * ((i * .37) % 1), s.height * ((i * .23 + .1) % 1)), 18.0 + (i % 3) * 10, dot);
    }
    final tp = TextPainter(text: const TextSpan(text: 'LIQUID GLASS', style: TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: 3)), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset((s.width - tp.width) / 2, s.height / 2 - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _TierTile extends StatelessWidget {
  const _TierTile({required this.tier, required this.selected, required this.onTap});
  final GlassTier tier;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (title, desc, bars, color) = switch (tier) {
      GlassTier.light => ('Light', 'Frosted blur with a painted rim light. Easiest on battery.', 1, const Color(0xFF34C759)),
      GlassTier.medium => ('Medium', 'Real refraction and specular highlights on key surfaces.', 2, const Color(0xFFFFC857)),
      GlassTier.ultra => ('Ultra', 'Refraction, dispersion, flowing distortion and a touch lens.', 3, const Color(0xFFFF6A5E)),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(children: <Widget>[
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 24,
            height: 24,
            decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? kSettingsAccent : Colors.transparent, border: Border.all(color: selected ? Colors.white : Colors.white38, width: 1.6)),
            child: selected ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(desc, style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 13, height: 1.3)),
            ]),
          ),
          const SizedBox(width: 10),
          Column(children: <Widget>[
            Row(children: <Widget>[
              for (var b = 0; b < 3; b++) Container(margin: const EdgeInsets.only(left: 3), width: 6, height: 14, decoration: BoxDecoration(color: b < bars ? color : Colors.white24, borderRadius: BorderRadius.circular(3))),
            ]),
            const SizedBox(height: 3),
            Text('GPU', style: TextStyle(color: Colors.white.withAlpha(110), fontSize: 9.5, letterSpacing: 1)),
          ]),
        ]),
      ),
    );
  }
}

class _IslandCard extends StatelessWidget {
  const _IslandCard({required this.style, required this.title, required this.subtitle, required this.selected, required this.onTap});
  final IslandStyle style;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        Haptic.tap();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: <Widget>[
          Container(
            width: 92,
            height: 54,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: Colors.black.withAlpha(120), border: Border.all(color: selected ? kSettingsAccent : Colors.white24, width: selected ? 2 : .8)),
            child: CustomPaint(painter: _IslandThumb(style)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 12.5, height: 1.3)),
            ]),
          ),
          if (selected) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.check_circle_rounded, color: kSettingsAccent)),
        ]),
      ),
    );
  }
}

class _IslandThumb extends CustomPainter {
  _IslandThumb(this.style);
  final IslandStyle style;
  @override
  void paint(Canvas canvas, Size s) {
    final black = Paint()..color = Colors.black;
    final edge = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    switch (style) {
      case IslandStyle.dynamicIsland:
        final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(s.width / 2 - 8, 14), width: 46, height: 14), const Radius.circular(8));
        canvas.drawRRect(r, black);
        canvas.drawRRect(r, edge);
        canvas.drawCircle(Offset(s.width / 2 + 24, 14), 7, black);
        canvas.drawCircle(Offset(s.width / 2 + 24, 14), 7, edge);
        break;
      case IslandStyle.peel:
        final r = RRect.fromRectAndRadius(Rect.fromLTWH(s.width - 44, 8, 34, 12), const Radius.circular(7));
        canvas.drawRRect(r, Paint()..color = Colors.white.withAlpha(90));
        canvas.drawRRect(r, edge);
        final card = RRect.fromRectAndRadius(Rect.fromLTWH(s.width - 70, 24, 60, 20), const Radius.circular(8));
        canvas.drawRRect(card, Paint()..color = Colors.white.withAlpha(60));
        break;
      case IslandStyle.corona:
        canvas.drawCircle(Offset(s.width / 2, 16), 7, black);
        canvas.drawArc(Rect.fromCircle(center: Offset(s.width / 2, 16), radius: 11), -1.2, 3.4, false, Paint()
          ..color = const Color(0xFFFFB86B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round);
        canvas.drawCircle(Offset(s.width / 2 + 17, 30), 4, Paint()..color = const Color(0xFF7AA2FF));
        break;
      case IslandStyle.off:
        canvas.drawCircle(Offset(s.width / 2, 16), 4, Paint()..color = Colors.white24);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _IslandThumb old) => old.style != style;
}

/// Mini phone that plays the chosen app-open animation so you can tune it live.
class _OpenPreview extends StatefulWidget {
  const _OpenPreview();
  @override
  State<_OpenPreview> createState() => _OpenPreviewState();
}

class _OpenPreviewState extends State<_OpenPreview> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    final ms = (420 / Prefs.i.openSpeed.clamp(.4, 2.5).toDouble()).round();
    _c.duration = Duration(milliseconds: ms);
    _c.value = 0;
    await _c.forward();
    await Future<void>.delayed(const Duration(milliseconds: 380));
    if (!mounted) return;
    _c.duration = Duration(milliseconds: (ms * .8).round());
    await _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(children: <Widget>[
        Container(
          width: 112,
          height: 200,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white30, width: 1.4), color: Colors.black.withAlpha(90)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LayoutBuilder(builder: (context, box) {
              final screen = Offset.zero & box.biggest;
              final from = Rect.fromCenter(center: Offset(box.maxWidth * .5, box.maxHeight * .72), width: 30, height: 30);
              return AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final t = _c.value;
                  final b = Prefs.i.openBounce * 2.2;
                  final u = t - 1;
                  final e = _c.status == AnimationStatus.reverse ? Curves.easeInCubic.transform(t) : (u * u * ((b + 1) * u + b) + 1);
                  final style = Prefs.i.openStyle;
                  Rect r = Rect.lerp(from, screen, e)!.intersect(screen);
                  if (style == AppOpenStyle.fade) r = screen;
                  final radius = Prefs.i.openCorner * (1 - t) * .5 + 6;
                  return Stack(children: <Widget>[
                    Positioned.fromRect(
                      rect: from,
                      child: Container(decoration: BoxDecoration(color: kSettingsAccent, borderRadius: BorderRadius.circular(9))),
                    ),
                    if (t > 0 && style != AppOpenStyle.none && style != AppOpenStyle.system)
                      Positioned.fromRect(
                        rect: r,
                        child: Opacity(
                          opacity: style == AppOpenStyle.fade ? t.clamp(0.0, 1.0).toDouble() : 1,
                          child: Container(decoration: BoxDecoration(color: Color.lerp(kSettingsAccent, const Color(0xFF14172B), t), borderRadius: BorderRadius.circular(style == AppOpenStyle.bloom ? r.shortestSide / 2 : radius))),
                        ),
                      ),
                  ]);
                },
              );
            }),
          ),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            const Text('Live preview', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Tune style, speed, bounce and corners below, then replay.', style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 13, height: 1.3)),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _play, icon: const Icon(Icons.play_arrow_rounded), label: const Text('Replay')),
          ]),
        ),
      ]),
    );
  }
}
