import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import '../core/haptics.dart';
import '../settings/settings_ui.dart';
import 'vault_store.dart';

/// Private notes behind a PIN (and optional biometrics once a PIN exists).
class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});
  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

enum _Stage { loading, create, confirm, locked, open }

class _VaultScreenState extends State<VaultScreen> {
  final VaultStore _store = VaultStore.i;
  _Stage _stage = _Stage.loading;
  String _pin = '';
  String _first = '';
  String? _msg;
  int _lockLeft = 0;
  Timer? _timer;
  List<VaultNote> _notes = <VaultNote>[];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    final has = await _store.hasPin();
    if (!mounted) return;
    setState(() => _stage = has ? _Stage.locked : _Stage.create);
    if (has) _tickLock();
  }

  Future<void> _tickLock() async {
    _timer?.cancel();
    final left = await _store.lockedFor();
    if (!mounted) return;
    setState(() => _lockLeft = left);
    if (left > 0) _timer = Timer(const Duration(seconds: 1), _tickLock);
  }

  Future<void> _biometric() async {
    try {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) return;
      final ok = await auth.authenticate(localizedReason: 'Open your vault');
      if (ok) await _unlock();
    } catch (_) {}
  }

  Future<void> _unlock() async {
    final n = await _store.notes();
    if (!mounted) return;
    setState(() {
      _notes = n;
      _stage = _Stage.open;
      _pin = '';
      _msg = null;
    });
  }

  Future<void> _digit(String d) async {
    if (_lockLeft > 0 || _pin.length >= 6) return;
    Haptic.tap();
    setState(() => _pin += d);
  }

  Future<void> _submit() async {
    if (_pin.length < 4) {
      setState(() => _msg = 'Use at least 4 digits');
      return;
    }
    switch (_stage) {
      case _Stage.create:
        setState(() {
          _first = _pin;
          _pin = '';
          _msg = 'Enter it once more to confirm';
          _stage = _Stage.confirm;
        });
        break;
      case _Stage.confirm:
        if (_pin == _first) {
          await _store.setPin(_pin);
          await _unlock();
        } else {
          Haptic.medium();
          setState(() {
            _pin = '';
            _first = '';
            _msg = 'PINs did not match. Start again';
            _stage = _Stage.create;
          });
        }
        break;
      case _Stage.locked:
        final ok = await _store.verify(_pin);
        if (ok) {
          await _unlock();
        } else {
          Haptic.medium();
          final left = await _store.failsLeft();
          await _tickLock();
          if (!mounted) return;
          setState(() {
            _pin = '';
            _msg = _lockLeft > 0 ? 'Too many attempts' : 'Wrong PIN. $left tries left';
          });
        }
        break;
      default:
        break;
    }
  }

  Future<void> _edit([VaultNote? note]) async {
    final n = note ?? VaultNote(id: DateTime.now().microsecondsSinceEpoch.toString(), title: '', body: '', updated: DateTime.now());
    final isNew = note == null;
    final res = await Navigator.of(context).push<String>(MaterialPageRoute<String>(builder: (_) => _NoteEditor(note: n, isNew: isNew)));
    if (res == null) return;
    if (res == 'delete') {
      _notes.removeWhere((e) => e.id == n.id);
    } else if (res == 'save') {
      n.updated = DateTime.now();
      if (n.title.trim().isEmpty && n.body.trim().isEmpty) {
        _notes.removeWhere((e) => e.id == n.id);
      } else if (isNew) {
        _notes.insert(0, n);
      }
    }
    _notes.sort((a, b) => b.updated.compareTo(a.updated));
    await _store.saveNotes(_notes);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_stage == _Stage.open) {
      return SettingsScaffold(
        title: 'Vault',
        trailing: GestureDetector(
          onTap: () => _edit(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(color: kSettingsAccent, borderRadius: BorderRadius.circular(20)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: <Widget>[Icon(Icons.add_rounded, color: Colors.white, size: 18), SizedBox(width: 4), Text('New note', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))]),
          ),
        ),
        children: <Widget>[
          if (_notes.isEmpty)
            const SettingsGroup(footer: 'Notes are stored encrypted on this device and only open with your PIN.', children: <Widget>[SettingsTile(title: 'No notes yet', subtitle: 'Tap New note to write your first private note', icon: Icons.lock_rounded)])
          else
            SettingsGroup(
              footer: 'Stored encrypted on this device.',
              children: <Widget>[
                for (final n in _notes)
                  SettingsTile(
                    title: n.title.trim().isEmpty ? 'Untitled' : n.title,
                    subtitle: n.body.trim().isEmpty ? 'Empty note' : n.body.trim().split('\n').first,
                    icon: Icons.sticky_note_2_rounded,
                    iconColor: const Color(0xFFFFB84D),
                    onTap: () => _edit(n),
                  ),
              ],
            ),
          SettingsGroup(children: <Widget>[
            SettingsTile(
              title: 'Change PIN',
              icon: Icons.pin_rounded,
              onTap: () => setState(() {
                _pin = '';
                _first = '';
                _msg = 'Choose a new PIN';
                _stage = _Stage.create;
              }),
            ),
            SettingsTile(
              title: 'Erase vault',
              subtitle: 'Deletes the PIN and every note',
              icon: Icons.delete_forever_rounded,
              iconColor: const Color(0xFFFF5A52),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Erase vault?'),
                    content: const Text('All notes and the PIN will be permanently deleted.'),
                    actions: <Widget>[TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Erase'))],
                  ),
                );
                if (ok == true) {
                  await _store.wipe();
                  if (mounted) Navigator.of(context).pop();
                }
              },
            ),
          ]),
        ],
      );
    }
    return _pinPad();
  }

  Widget _pinPad() {
    final title = switch (_stage) {
      _Stage.create => 'Create a PIN',
      _Stage.confirm => 'Confirm PIN',
      _ => 'Enter PIN',
    };
    return SettingsScaffold(
      title: 'Vault',
      children: <Widget>[
        const SizedBox(height: 10),
        Center(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700))),
        const SizedBox(height: 18),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
          for (var k = 0; k < 6; k++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.symmetric(horizontal: 7),
              width: 14,
              height: 14,
              decoration: BoxDecoration(shape: BoxShape.circle, color: k < _pin.length ? Colors.white : Colors.white.withAlpha(36), border: Border.all(color: Colors.white54, width: .8)),
            ),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 22,
          child: Center(
            child: Text(_lockLeft > 0 ? 'Locked. Try again in ${_lockLeft}s' : (_msg ?? ''), style: TextStyle(color: _lockLeft > 0 ? const Color(0xFFFF7A70) : Colors.white70, fontSize: 14)),
          ),
        ),
        const SizedBox(height: 16),
        for (final row in const <List<String>>[<String>['1', '2', '3'], <String>['4', '5', '6'], <String>['7', '8', '9'], <String>['bio', '0', 'del']])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              for (final k in row) _key(k),
            ]),
          ),
        const SizedBox(height: 10),
        Center(
          child: FilledButton(
            onPressed: _lockLeft > 0 || _pin.length < 4 ? null : _submit,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 4), child: Text(_stage == _Stage.locked ? 'Unlock' : 'Continue')),
          ),
        ),
      ],
    );
  }

  Widget _key(String k) {
    final isBio = k == 'bio';
    final empty = isBio && _stage != _Stage.locked;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: GestureDetector(
        onTap: empty
            ? null
            : () {
                if (k == 'del') {
                  if (_pin.isNotEmpty) setState(() => _pin = _pin.substring(0, _pin.length - 1));
                  HapticFeedback.selectionClick();
                } else if (isBio) {
                  _biometric();
                } else {
                  _digit(k);
                }
              },
        child: Container(
          width: 74,
          height: 74,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: empty ? Colors.transparent : Colors.white.withAlpha(k == 'del' || isBio ? 0 : 30)),
          child: empty
              ? const SizedBox.shrink()
              : k == 'del'
                  ? const Icon(Icons.backspace_outlined, color: Colors.white)
                  : isBio
                      ? const Icon(Icons.fingerprint_rounded, color: Colors.white, size: 30)
                      : Text(k, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }
}

class _NoteEditor extends StatefulWidget {
  const _NoteEditor({required this.note, required this.isNew});
  final VaultNote note;
  final bool isNew;
  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final TextEditingController _t = TextEditingController(text: widget.note.title);
  late final TextEditingController _b = TextEditingController(text: widget.note.body);

  @override
  void dispose() {
    _t.dispose();
    _b.dispose();
    super.dispose();
  }

  void _commit() {
    widget.note.title = _t.text;
    widget.note.body = _b.text;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _commit();
        Navigator.of(context).pop('save');
      },
      child: SettingsScaffold(
        title: widget.isNew ? 'New note' : 'Note',
        trailing: widget.isNew
            ? null
            : IconButton(
                onPressed: () => Navigator.of(context).pop('delete'),
                icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF7A70)),
              ),
        children: <Widget>[
          SettingsGroup(children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(controller: _t, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700), decoration: const InputDecoration(hintText: 'Title', hintStyle: TextStyle(color: Colors.white38), border: InputBorder.none)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(controller: _b, minLines: 8, maxLines: null, style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.4), decoration: const InputDecoration(hintText: 'Write something private…', hintStyle: TextStyle(color: Colors.white38), border: InputBorder.none)),
            ),
          ]),
        ],
      ),
    );
  }
}
