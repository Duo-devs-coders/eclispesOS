# ExclipseOS v0.7 — Launcher Security & Unlock Experience

## 18 unlock styles

### Fingerprint — 6 styles
1. Halo Pulse
2. Glass Ripple
3. Eclipse Orbit
4. Scan Line
5. Constellation
6. Liquid Wave

The selected sensor location can be:
- Back
- Side
- On-screen

The location changes the visual sensor placement. Android does not provide a
reliable public API that tells a third-party launcher whether a fingerprint
sensor is physically on the back, side, or under the display, so ExclipseOS
uses an explicit user setting.

### Face — 6 styles
1. Face ID Scan
2. Depth Grid
3. Orbital Mesh
4. Dot Matrix
5. Liquid Frame
6. Eclipse Portal

These are iOS/Face-ID-inspired visuals, not a copy of Apple's proprietary
animation. The actual biometric verification is performed by Android's
secure biometric subsystem.

### Password — 6 styles
1. Glass Keypad
2. Eclipse Dots
3. Orbit Digits
4. Liquid Keys
5. Magnetic Keys
6. Depth Unlock

## Boot experience

There are also 6 boot styles: Eclipse Bloom, Liquid Tunnel, Particle Orbit, Glass Shatter, Horizon Sweep, and Constellation Rise.


ExclipseOS now has a security gate which can be placed directly over the
launcher. It begins with an animated Eclipse boot splash and then transitions
into the configured authentication experience.

## Separate ExclipseOS password

The launcher password is separate from the phone's Android lock credential.
Only a salted SHA-256 verifier is stored, inside Flutter Secure Storage.
The plaintext password is never stored.

## Biometrics

The project uses `local_auth` for on-device biometric authentication.
Fingerprint/face data is never exposed to ExclipseOS. Android performs the
actual biometric verification and only returns the authentication result.

## Hidden apps

Hidden app package names are stored in secure storage and can be managed from
Security Settings. The launcher can use this list to filter the app drawer
and search results.

## Important Android limitation

A normal third-party launcher cannot replace or bypass Android's secure
system lock screen. Therefore the ExclipseOS password/biometric gate protects
the launcher after Android has already unlocked the phone.

The app's custom Face-ID-style success/denied animation runs before/after the
Android biometric prompt. The Android biometric prompt itself is controlled
by the operating system and cannot be completely replaced by Flutter.

## Dependency setup

Run:

flutter pub get

Then build:

flutter build apk --debug
