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
