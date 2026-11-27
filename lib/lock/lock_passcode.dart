import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Lock-screen passcode. Never stored in plain text: PBKDF2-HMAC-SHA256 (random salt,
/// 20,000 rounds) kept in Android Keystore-backed secure storage, constant-time compare,
/// and persistent escalating lockouts after failed attempts.
class LockPasscode extends ChangeNotifier {
  LockPasscode._();
  static final LockPasscode i = LockPasscode._();

  static const FlutterSecureStorage _s = FlutterSecureStorage();
  static const _kHash = 'exclipse.lock.pin.v1';
  static const _kFails = 'exclipse.lock.fails';
  static const _kUntil = 'exclipse.lock.until';
  static const int rounds = 20000;

  bool? _has;
  bool get hasCached => _has ?? false;

  Future<bool> has() async {
    _has = (await _s.read(key: _kHash)) != null;
    return _has!;
  }

  static List<int> _pbkdf2(String pin, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    var u = hmac.convert(<int>[...salt, 0, 0, 0, 1]).bytes;
    final out = List<int>.from(u);
    for (var n = 1; n < rounds; n++) {
      u = hmac.convert(u).bytes;
      for (var k = 0; k < out.length; k++) {
        out[k] ^= u[k];
      }
    }
    return out;
  }

  static bool _eq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var k = 0; k < a.length; k++) {
      d |= a[k] ^ b[k];
    }
    return d == 0;
  }

  Future<void> set(String pin) async {
    final r = Random.secure();
    final salt = List<int>.generate(16, (_) => r.nextInt(256));
    final h = _pbkdf2(pin, salt);
    await _s.write(key: _kHash, value: '${base64Url.encode(salt)}.${base64Url.encode(h)}');
    await _s.write(key: _kFails, value: '0');
    await _s.delete(key: _kUntil);
    _has = true;
    notifyListeners();
  }

  Future<void> remove() async {
    await _s.delete(key: _kHash);
    await _s.delete(key: _kFails);
    await _s.delete(key: _kUntil);
    _has = false;
    notifyListeners();
  }

  /// Seconds left on the lockout (0 = free).
  Future<int> lockedFor() async {
    final until = int.tryParse(await _s.read(key: _kUntil) ?? '') ?? 0;
    final left = until - DateTime.now().millisecondsSinceEpoch;
    return left <= 0 ? 0 : (left / 1000).ceil();
  }

  Future<int> triesLeft() async {
    final f = int.tryParse(await _s.read(key: _kFails) ?? '') ?? 0;
    return max(0, 5 - (f % 5));
  }

  Future<bool> verify(String pin) async {
    if (await lockedFor() > 0) return false;
    final raw = await _s.read(key: _kHash);
    if (raw == null || !raw.contains('.')) return false;
    final parts = raw.split('.');
    final ok = _eq(_pbkdf2(pin, base64Url.decode(parts[0])), base64Url.decode(parts[1]));
    var fails = int.tryParse(await _s.read(key: _kFails) ?? '') ?? 0;
    if (ok) {
      await _s.write(key: _kFails, value: '0');
      return true;
    }
    fails++;
    await _s.write(key: _kFails, value: '$fails');
    if (fails % 5 == 0) {
      final secs = min(1800, 30 * (1 << min(6, fails ~/ 5 - 1)));
      await _s.write(key: _kUntil, value: '${DateTime.now().millisecondsSinceEpoch + secs * 1000}');
    }
    return false;
  }
}
