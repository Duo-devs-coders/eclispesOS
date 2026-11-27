import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class VaultNote {
  VaultNote({required this.id, required this.title, required this.body, required this.updated});
  final String id;
  String title;
  String body;
  DateTime updated;

  Map<String, dynamic> toJson() => <String, dynamic>{'id': id, 'title': title, 'body': body, 'updated': updated.millisecondsSinceEpoch};
  static VaultNote fromJson(Map<String, dynamic> m) => VaultNote(
        id: m['id'] as String,
        title: (m['title'] as String?) ?? '',
        body: (m['body'] as String?) ?? '',
        updated: DateTime.fromMillisecondsSinceEpoch((m['updated'] as num?)?.toInt() ?? 0),
      );
}

/// PIN-protected notes. The PIN is stored as salted SHA-256 (iterated), failed attempts
/// lock the vault with growing delays, and notes live in Android Keystore-backed secure storage.
class VaultStore {
  VaultStore._();
  static final VaultStore i = VaultStore._();

  static const FlutterSecureStorage _s = FlutterSecureStorage();
  static const _kPin = 'exclipse.vault.pin.v2';
  static const _kNotes = 'exclipse.vault.notes.v2';
  static const _kFails = 'exclipse.vault.fails';
  static const _kLock = 'exclipse.vault.lockUntil';

  Future<bool> hasPin() async => (await _s.read(key: _kPin)) != null;

  String _hash(List<int> salt, String pin) {
    var d = <int>[...salt, ...utf8.encode(pin)];
    for (var k = 0; k < 2000; k++) {
      d = sha256.convert(<int>[...d, ...salt]).bytes;
    }
    return base64Url.encode(d);
  }

  Future<void> setPin(String pin) async {
    final r = Random.secure();
    final salt = List<int>.generate(16, (_) => r.nextInt(256));
    await _s.write(key: _kPin, value: '${base64Url.encode(salt)}.${_hash(salt, pin)}');
    await _s.write(key: _kFails, value: '0');
    await _s.delete(key: _kLock);
  }

  /// Seconds left on the current lockout (0 when free).
  Future<int> lockedFor() async {
    final raw = await _s.read(key: _kLock);
    final until = int.tryParse(raw ?? '') ?? 0;
    final left = until - DateTime.now().millisecondsSinceEpoch;
    return left <= 0 ? 0 : (left / 1000).ceil();
  }

  Future<bool> verify(String pin) async {
    if (await lockedFor() > 0) return false;
    final raw = await _s.read(key: _kPin);
    if (raw == null || !raw.contains('.')) return false;
    final parts = raw.split('.');
    final ok = _hash(base64Url.decode(parts.first), pin) == parts.last;
    var fails = int.tryParse(await _s.read(key: _kFails) ?? '') ?? 0;
    if (ok) {
      await _s.write(key: _kFails, value: '0');
      return true;
    }
    fails++;
    await _s.write(key: _kFails, value: '$fails');
    if (fails >= 5) {
      final secs = min(900, 15 * (1 << min(6, fails - 5)));
      await _s.write(key: _kLock, value: '${DateTime.now().millisecondsSinceEpoch + secs * 1000}');
    }
    return false;
  }

  Future<int> failsLeft() async {
    final f = int.tryParse(await _s.read(key: _kFails) ?? '') ?? 0;
    return max(0, 5 - f);
  }

  Future<List<VaultNote>> notes() async {
    final raw = await _s.read(key: _kNotes);
    if (raw == null) return <VaultNote>[];
    try {
      final list = (jsonDecode(raw) as List).map((e) => VaultNote.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      list.sort((a, b) => b.updated.compareTo(a.updated));
      return list;
    } catch (_) {
      return <VaultNote>[];
    }
  }

  Future<void> saveNotes(List<VaultNote> notes) => _s.write(key: _kNotes, value: jsonEncode(notes.map((e) => e.toJson()).toList()));

  Future<void> wipe() async {
    await _s.delete(key: _kPin);
    await _s.delete(key: _kNotes);
    await _s.delete(key: _kFails);
    await _s.delete(key: _kLock);
  }
}
