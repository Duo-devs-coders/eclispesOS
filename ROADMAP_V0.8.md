# ExclipseOS v0.8 roadmap / integration checklist

The project now contains the architecture for the requested feature family. The next device-testing pass should wire each item against the target Android OEM and version.

- [ ] Persist theme/motion settings to SharedPreferences.
- [ ] Wire adaptive theme controller into the root MaterialApp.
- [ ] Wire ExclipseGestureEngine around the final HomeShell gesture surface.
- [ ] Connect magnetic icon forces to the drag-reflow engine's live positions.
- [ ] Replace the demo Widget Studio preview with provider-specific AppWidgetHost previews where provider metadata is available.
- [ ] Add a native WallpaperService/WallpaperManager integration if ExclipseOS should manage wallpapers itself.
- [ ] Add real Android system setting intents for protected Control Center actions where permitted.
- [ ] Expand Exclipse Vault to encrypted file/document storage.
- [ ] Synchronize Android activity lifecycle with icon launch transition state.
- [ ] Add OEM-specific cutout/status-area tuning.
- [ ] Device QA on back, side and under-display fingerprint phones.
- [ ] Device QA for Android face authentication where the OEM exposes face biometric support.
