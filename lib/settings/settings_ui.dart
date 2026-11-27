import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../glass/liquid_glass.dart';
import '../islands/island_host.dart';
import '../launcher/ui/wallpaper.dart';

const Color kSettingsAccent = Color(0xFF7AA2FF);

/// Page shell used by every settings screen: wallpaper, soft scrim, big title,
/// glass back button, scrolling content and an optional floating bottom bar.
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({super.key, required this.title, required this.children, this.bottom, this.bottomPad = 32, this.trailing});
  final String title;
  final List<Widget> children;
  final Widget? bottom;
  final double bottomPad;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Theme(
      data: Theme.of(context).copyWith(brightness: Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: <Widget>[
          const WallpaperLayer(blur: 0),
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Colors.black.withAlpha(120), Colors.black.withAlpha(170)])))),
          ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, pad.top + 8, 16, pad.bottom + bottomPad),
            children: <Widget>[
              Row(children: <Widget>[
                if (Navigator.of(context).canPop())
                  GestureDetector(
                    onTap: () {
                      Haptic.light();
                      Navigator.of(context).maybePop();
                    },
                    child: const LiquidGlass(radius: 22, level: GlassLevel.card, interactive: true, child: SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: Colors.white))),
                  ),
                const Spacer(),
                if (trailing != null) trailing!,
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 18, 6, 18),
                child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -.8)),
              ),
              ...children,
            ],
          ),
          if (bottom != null) Positioned(left: 0, right: 0, bottom: pad.bottom + 14, child: bottom!),
          const IslandHost(),
        ]),
      ),
    );
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, this.footer, required this.children});
  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(children[i]);
      if (i != children.length - 1) rows.add(Divider(height: 1, thickness: .6, indent: 16, endIndent: 16, color: Colors.white.withAlpha(22)));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Text(title!.toUpperCase(), style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
          ),
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: Colors.white.withAlpha(24),
                border: Border.all(color: Colors.white.withAlpha(34), width: .8),
              ),
              child: Column(children: rows),
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Text(footer!, style: TextStyle(color: Colors.white.withAlpha(130), fontSize: 12.5, height: 1.35)),
          ),
      ]),
    );
  }
}

class _IconChip extends StatelessWidget {
  const _IconChip(this.icon, this.color);
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: 32,
        height: 32,
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[color, Color.lerp(color, Colors.black, .35)!])),
        child: Icon(icon, size: 18, color: Colors.white),
      );
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({super.key, required this.title, this.subtitle, this.icon, this.iconColor = kSettingsAccent, this.trailing, this.onTap});
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color iconColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              Haptic.tap();
              onTap!();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(children: <Widget>[
          if (icon != null) _IconChip(icon!, iconColor),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
              if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 13, height: 1.3))),
            ]),
          ),
          if (trailing != null) trailing! else if (onTap != null) Icon(Icons.chevron_right_rounded, color: Colors.white.withAlpha(110)),
        ]),
      ),
    );
  }
}

class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({super.key, required this.title, this.subtitle, required this.value, required this.onChanged, this.icon, this.iconColor = kSettingsAccent});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return SettingsTile(
      title: title,
      subtitle: subtitle,
      icon: icon,
      iconColor: iconColor,
      onTap: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: (v) {
        Haptic.tap();
        onChanged(v);
      }),
    );
  }
}

class SettingsSlider extends StatelessWidget {
  const SettingsSlider({super.key, required this.title, required this.value, required this.min, required this.max, required this.onChanged, this.display, this.divisions});
  final String title;
  final double value;
  final double min;
  final double max;
  final String? display;
  final int? divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(children: <Widget>[
        Row(children: <Widget>[
          Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
          Text(display ?? value.toStringAsFixed(2), style: TextStyle(color: Colors.white.withAlpha(160), fontSize: 14, fontFeatures: const <ui.FontFeature>[ui.FontFeature.tabularFigures()])),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(activeTrackColor: kSettingsAccent, thumbColor: Colors.white),
          child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged),
        ),
      ]),
    );
  }
}

class SettingsChoice<T> extends StatelessWidget {
  const SettingsChoice({super.key, required this.title, required this.value, required this.options, required this.onChanged, this.subtitle});
  final String title;
  final String? subtitle;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
        if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: TextStyle(color: Colors.white.withAlpha(140), fontSize: 12.5))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final e in options.entries)
            GestureDetector(
              onTap: () {
                Haptic.tap();
                onChanged(e.key);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: e.key == value ? kSettingsAccent.withAlpha(200) : Colors.white.withAlpha(24),
                  border: Border.all(color: e.key == value ? Colors.white.withAlpha(120) : Colors.white.withAlpha(28), width: .8),
                ),
                child: Text(e.value, style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: e.key == value ? FontWeight.w700 : FontWeight.w500)),
              ),
            ),
        ]),
      ]),
    );
  }
}
