# ExclipseOS

A liquid-glass Android launcher built with Flutter plus a Kotlin native layer.

## What's inside
- **Liquid glass** (real fragment-shader refraction, specular, dispersion, flow, touch lens) in three tiers:
  Light (frosted + rim light), Medium (refraction), Ultra (everything). An adaptive governor steps the tier down on slow frames.
  Needs the Impeller renderer; otherwise it falls back to frosted glass.
- **Three islands**: Dynamic Island (two activities, liquid bubble for the second), Peel (edge pin that peels open), Corona (eclipse ring around the camera).
- **Home screen**: iOS-style flow layout, folders by dwell, real Android widgets (AppWidgetHost), built-in widgets, edit mode, resize, pages, dock.
- **App-open animation**: zoom / bloom / rise / fade / system / none with speed, bounce and corner controls.
- **Lock screen** (glass clock, widgets, mock fingerprint, 7 unlock animations), **adaptive widgets** (clock, battery, app folder, photo, video, to-do, countdown, year, focus timer, toggles).
- **Control Center, Notification Center, Search (with calculator and commands), App Drawer, Vault, Security gate, Widget Studio.**

## Required setup on the device
1. Install, then set ExclipseOS as the default home app (Settings → System).
2. Grant **Notification Access** (Settings → System) for islands, now playing and the notification panel.

## Honest limitations
- Islands render inside the launcher only (not over other apps).
- Android does not let launchers toggle Wi-Fi/Bluetooth silently, so those buttons open the system panels.
- Weather widget removed (no data source).

## Build
`flutter pub get && flutter build apk` (CI: `.github/workflows/android.yml`). The code was written without a compiler, so expect to fix a few compile errors on the first build; see `CHECKPOINT.md`.
