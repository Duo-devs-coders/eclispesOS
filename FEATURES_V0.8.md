# ExclipseOS v0.8 — Unified Experience

This release folds the new design ideas into the launcher architecture.

## Eclipse Mode
- Solar, Eclipse, Midnight, Aurora, Frost and AMOLED visual modes.
- Adaptive time-of-day presentation.
- Layered depth-of-field/parallax hooks.
- Accent, icon shape and glass tuning hooks.

## Unified motion
- Full, Balanced, Minimal and Off animation intensity.
- Central gesture engine for drawer, search, Control Center and multitasking.
- Magnetic interaction hooks for home icons.
- Spring-like page and item settling remain in the home interaction engine.

## Living Interface
- Dynamic Island remains the live surface for media/notifications.
- Living Activity component supports music, timer, download, charging and notification states.
- Media session data continues to feed the same surface.

## Launch/return animation
- Existing native activity lifecycle bridge is retained.
- Flutter launch transition component provides the visual side of icon-to-app/return motion.
- Android remains responsible for protected system transition behavior.

## Widget Studio
- New Widget Studio UI previews custom Exclipse widgets before placement.
- Clock, weather, battery, calendar and media preview templates.
- Radius and glass controls.
- Native Android AppWidgetHost integration from v0.5/v0.6 remains available for real third-party widgets.

## Exclipse Vault
- Separate private area with secure PIN storage using flutter_secure_storage.
- Intended foundation for private files, notes and hidden content.
- Biometric protection can be layered on top using the existing launcher security system.

## GLSL Liquid Glass
- Added `shaders/liquid_glass.frag`.
- `LiquidGlass` now loads the Flutter runtime shader and renders an animated GLSL highlight/distortion layer over the real backdrop blur.
- The shader is declared under the Flutter `shaders:` asset section.

## Existing systems retained
- Persistent app/widget grid.
- Drag/reflow and folders.
- Native AppWidgetHost and widget previews/configuration.
- Notification access and media-session bridge.
- Six fingerprint, six face, six password and six boot visual styles.
- Hidden apps and ExclipseOS security gate.
- Control Center and swipe search.

## Android reality checks
ExclipseOS cannot replace Android's protected lock screen, system Recents UI, or silently control protected radios. Android biometric verification is performed by Android; ExclipseOS only controls its own visual gate and post-system-unlock experience.
