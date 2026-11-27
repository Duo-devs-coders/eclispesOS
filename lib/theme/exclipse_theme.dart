import 'package:flutter/material.dart';
import '../core/prefs.dart';

class ExclipseTheme {
  static ThemeData build(Prefs p) {
    final dark = p.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: Color(p.accent),
      brightness: dark ? Brightness.dark : Brightness.light,
    );
    final bg = switch (p.theme) {
      ExclipseThemeMode.amoled => const Color(0xFF000000),
      ExclipseThemeMode.midnight => const Color(0xFF070A14),
      ExclipseThemeMode.eclipse => const Color(0xFF08090D),
      ExclipseThemeMode.solar => const Color(0xFFF6F4EF),
      ExclipseThemeMode.frost => const Color(0xFFEFF4F8),
    };
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: dark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: bg,
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
      }),
      sliderTheme: SliderThemeData(
        trackHeight: 5,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: (dark ? Colors.white : Colors.black).withAlpha(36),
        thumbColor: Colors.white,
        overlayShape: SliderComponentShape.noOverlay,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? const Color(0xFF34C759) : (dark ? Colors.white24 : Colors.black26),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }

  /// Colors used by the home wallpaper presets: [top, mid, bottom, accent blob].
  static List<Color> wallpaperColors(WallpaperKind k) {
    switch (k) {
      case WallpaperKind.eclipse:
        return const [Color(0xFF05060A), Color(0xFF141A33), Color(0xFF3A2A6B), Color(0xFFFFB86B)];
      case WallpaperKind.aurora:
        return const [Color(0xFF04141A), Color(0xFF0B3D4A), Color(0xFF1B7F6A), Color(0xFF7CFFB2)];
      case WallpaperKind.dusk:
        return const [Color(0xFF1B1030), Color(0xFF5B2A6E), Color(0xFFE2557A), Color(0xFFFFC27A)];
      case WallpaperKind.ocean:
        return const [Color(0xFF03162E), Color(0xFF0A4D8C), Color(0xFF27A3D8), Color(0xFFB9F2FF)];
      case WallpaperKind.ember:
        return const [Color(0xFF14070A), Color(0xFF5A1414), Color(0xFFD2491F), Color(0xFFFFD27A)];
      case WallpaperKind.mono:
        return const [Color(0xFF0B0B0D), Color(0xFF1B1C20), Color(0xFF34363C), Color(0xFFB8BCC8)];
      case WallpaperKind.image:
      case WallpaperKind.system:
        return const [Color(0xFF0B0B0D), Color(0xFF1B1C20), Color(0xFF34363C), Color(0xFFB8BCC8)];
    }
  }
}
