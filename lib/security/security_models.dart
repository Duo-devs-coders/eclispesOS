import 'package:flutter/foundation.dart';

enum UnlockMethod {
  password,
  fingerprint,
  face,
}

enum FingerprintLocation {
  back,
  side,
  screen,
}

enum FingerprintAnimationStyle {
  haloPulse,
  glassRipple,
  eclipseOrbit,
  scanLine,
  constellation,
  liquidWave,
}

enum FaceAnimationStyle {
  faceIdScan,
  depthGrid,
  orbitalMesh,
  dotMatrix,
  liquidFrame,
  eclipsePortal,
}

enum PasswordAnimationStyle {
  glassKeypad,
  eclipseDots,
  orbitDigits,
  liquidKeys,
  magneticKeys,
  depthUnlock,
}

enum BootAnimationStyle {
  eclipseBloom,
  liquidTunnel,
  particleOrbit,
  glassShatter,
  horizonSweep,
  constellationRise,
}

@immutable
class LauncherSecurityConfig {
  const LauncherSecurityConfig({
    this.enabled = false,
    this.passwordEnabled = false,
    this.biometricEnabled = false,
    this.unlockMethod = UnlockMethod.fingerprint,
    this.fingerprintLocation = FingerprintLocation.screen,
    this.fingerprintStyle = FingerprintAnimationStyle.glassRipple,
    this.faceStyle = FaceAnimationStyle.faceIdScan,
    this.passwordStyle = PasswordAnimationStyle.glassKeypad,
    this.bootAnimation = BootAnimationStyle.eclipseBloom,
    this.hiddenApps = const <String>[],
  });

  final bool enabled;
  final bool passwordEnabled;
  final bool biometricEnabled;
  final UnlockMethod unlockMethod;
  final FingerprintLocation fingerprintLocation;
  final FingerprintAnimationStyle fingerprintStyle;
  final FaceAnimationStyle faceStyle;
  final PasswordAnimationStyle passwordStyle;
  final BootAnimationStyle bootAnimation;
  final List<String> hiddenApps;

  LauncherSecurityConfig copyWith({
    bool? enabled,
    bool? passwordEnabled,
    bool? biometricEnabled,
    UnlockMethod? unlockMethod,
    FingerprintLocation? fingerprintLocation,
    FingerprintAnimationStyle? fingerprintStyle,
    FaceAnimationStyle? faceStyle,
    PasswordAnimationStyle? passwordStyle,
    BootAnimationStyle? bootAnimation,
    List<String>? hiddenApps,
  }) =>
      LauncherSecurityConfig(
        enabled: enabled ?? this.enabled,
        passwordEnabled: passwordEnabled ?? this.passwordEnabled,
        biometricEnabled: biometricEnabled ?? this.biometricEnabled,
        unlockMethod: unlockMethod ?? this.unlockMethod,
        fingerprintLocation: fingerprintLocation ?? this.fingerprintLocation,
        fingerprintStyle: fingerprintStyle ?? this.fingerprintStyle,
        faceStyle: faceStyle ?? this.faceStyle,
        passwordStyle: passwordStyle ?? this.passwordStyle,
        bootAnimation: bootAnimation ?? this.bootAnimation,
        hiddenApps: hiddenApps ?? this.hiddenApps,
      );
}
