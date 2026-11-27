import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'security_models.dart';

class LauncherSecurityStore {
  LauncherSecurityStore._();
  static final instance = LauncherSecurityStore._();

  static final _storage = FlutterSecureStorage();
  static const _configKey = 'exclipse.security.config';
  static const _passwordKey = 'exclipse.security.passwordHash';

  Future<LauncherSecurityConfig> load() async {
    final raw = await _storage.read(key: _configKey);
    if (raw == null) return const LauncherSecurityConfig();

    try {
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      return LauncherSecurityConfig(
        enabled: m['enabled'] == true,
        passwordEnabled: m['passwordEnabled'] == true,
        biometricEnabled: m['biometricEnabled'] == true,
        unlockMethod: UnlockMethod.values.byName(
          m['unlockMethod'] ?? UnlockMethod.fingerprint.name,
        ),
        fingerprintLocation: FingerprintLocation.values.byName(
          m['fingerprintLocation'] ?? FingerprintLocation.screen.name,
        ),
        fingerprintStyle: FingerprintAnimationStyle.values.byName(
          m['fingerprintStyle'] ?? FingerprintAnimationStyle.glassRipple.name,
        ),
        faceStyle: FaceAnimationStyle.values.byName(
          m['faceStyle'] ?? FaceAnimationStyle.faceIdScan.name,
        ),
        passwordStyle: PasswordAnimationStyle.values.byName(
          m['passwordStyle'] ?? PasswordAnimationStyle.glassKeypad.name,
        ),
        bootAnimation: BootAnimationStyle.values.byName(
          m['bootAnimation'] ?? BootAnimationStyle.eclipseBloom.name,
        ),
        hiddenApps: List<String>.from(m['hiddenApps'] ?? const []),
      );
    } catch (_) {
      return const LauncherSecurityConfig();
    }
  }

  Future<void> save(LauncherSecurityConfig c) async {
    await _storage.write(
      key: _configKey,
      value: jsonEncode({
        'enabled': c.enabled,
        'passwordEnabled': c.passwordEnabled,
        'biometricEnabled': c.biometricEnabled,
        'unlockMethod': c.unlockMethod.name,
        'fingerprintLocation': c.fingerprintLocation.name,
        'fingerprintStyle': c.fingerprintStyle.name,
        'faceStyle': c.faceStyle.name,
        'passwordStyle': c.passwordStyle.name,
        'bootAnimation': c.bootAnimation.name,
        'hiddenApps': c.hiddenApps,
      }),
    );
  }

  Future<void> setPassword(String password) async {
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final digest = sha256.convert([...salt, ...utf8.encode(password)]);
    await _storage.write(
      key: _passwordKey,
      value: '${base64UrlEncode(salt)}.${digest.toString()}',
    );
  }

  Future<bool> verifyPassword(String password) async {
    final raw = await _storage.read(key: _passwordKey);
    if (raw == null || !raw.contains('.')) return false;
    final parts = raw.split('.');
    final salt = base64Url.decode(parts.first);
    final digest = sha256.convert([...salt, ...utf8.encode(password)]);
    return digest.toString() == parts.last;
  }

  Future<bool> hasPassword() async =>
      await _storage.read(key: _passwordKey) != null;

  Future<void> clearPassword() async =>
      _storage.delete(key: _passwordKey);
}
