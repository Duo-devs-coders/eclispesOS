# Status
All planned files are written (Kotlin native, shader, core, glass, islands, home shell, settings, vault, main, pubspec).
Kotlin got a read-through review (3 small fixes). Dart did NOT get a review (hit the usage limit).
NOT compiled anywhere. First step on a machine with Flutter: `flutter pub get && flutter analyze`, fix errors, then build.

# v0.10 additions (also uncompiled)
Drop wave animation, long-press home menu (pages, grid, icon shape, wallpaper, lock), new adaptive widgets
(clock, calendar, battery, app folder, photo, video, todo, countdown, year progress, focus timer, quick toggles),
widget config sheet (tap a widget in edit mode), island animation settings, lock screen (lib/lock) with 7 unlock
animations + lock settings. New dependency: video_player. Native: SystemBridge.pickMedia.

# v0.11
Lock passcode (lib/lock/lock_passcode.dart, PBKDF2 + secure storage + lockout, keypad on lock screen, set/change/remove in lock settings). Notes, media, search, countdown, year, focus timer widgets now adaptive. Still uncompiled.

## v0.12 (uncompiled)
- Lock crash fix: no GlobalKey (LockController), constant-structure unlock wrapper.
- Designed passcode keypad (lib/lock/passcode_ui.dart, passcode_setup.dart).
- Fingerprint effects: flames, liquid, sparkle, electric, nebula (lib/lock/scan_effects.dart, pref lockScan).
- Perf: home offstage while locked, jiggle only in edit mode, animated wallpaper off by default, lock shine ultra-only.
- TODO next: islands rework (own feel per island, no bobbing 2nd bubble, centered icons), real liquid glass shader + controls.
- v0.12.1: lock widgets auto-placed under clock; position/height/spacing/order controls
- v0.13: islands (no hovering bubble, centered content, per-island spring feel), glass shader v2 (convex lens profile, shading) + controls glassCurve/glassShade/glassMagnify (uniforms appended after uDpr).
- v0.14: Hyper-style dynamic island (flank capsules -> blob -> card stack), glass v3 (stronger refraction/dispersion on medium+ultra, vibrancy, sheen)
- v0.15: DI back to flank-bubble style w/ swipe swap anim + drag spring-back; island controls panel (brightness/volume/torch/stopwatch, long-press top centre); Peel pin bigger
- v0.16: release APK workflow; relock on screen off (native receiver); lock screen: smaller defaults, clock/date position+font+colour+size, fingerprint/notif sizes, notifications never block fingerprint; widget long-press -> edit/drag; resize ghost + size badge; new home long-press menu (ui/home_menu.dart); DI: tap main/bubble opens, easier swipe-swap, peek stack + swipe-down fan, closed/open size sliders, accent glow; jelly app icons; error-widget suppression.
