import 'package:flutter/material.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import '../lock/lock_passcode.dart';
import '../lock/lock_screen.dart';
import 'settings_ui.dart';

class LockSettingsPage extends StatefulWidget {
  const LockSettingsPage({super.key, required this.apps});
  final List<LauncherApp> apps;
  @override
  State<LockSettingsPage> createState() => _LockSettingsPageState();
}

class _LockSettingsPageState extends State<LockSettingsPage> {
  final GlobalKey<LockScreenState> _key = GlobalKey<LockScreenState>();

  Future<String?> _askPin(String title, {String? hint}) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, obscureText: true, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(hintText: hint ?? '4 to 6 digits', counterText: ''), onSubmitted: (v) => Navigator.pop(d, v)),
        actions: <Widget>[TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('OK'))],
      ),
    );
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  bool _valid(String? v) => v != null && RegExp(r'^\d{4,6}$').hasMatch(v);

  Future<void> _setPasscode(bool has) async {
    if (has) {
      final cur = await _askPin('Current passcode');
      if (cur == null) return;
      if (!await LockPasscode.i.verify(cur)) {
        _toast(await LockPasscode.i.lockedFor() > 0 ? 'Too many attempts. Try later' : 'Wrong passcode');
        return;
      }
    }
    final a = await _askPin('New passcode');
    if (a == null) return;
    if (!_valid(a)) {
      _toast('Use 4 to 6 digits');
      return;
    }
    final b = await _askPin('Confirm passcode');
    if (b != a) {
      _toast('Passcodes did not match');
      return;
    }
    await LockPasscode.i.set(a);
    if (mounted) {
      setState(() {});
      _toast('Passcode saved');
    }
  }

  Future<void> _removePasscode() async {
    final cur = await _askPin('Current passcode');
    if (cur == null) return;
    if (await LockPasscode.i.verify(cur)) {
      await LockPasscode.i.remove();
      if (mounted) setState(() {});
      _toast('Passcode removed');
    } else {
      _toast(await LockPasscode.i.lockedFor() > 0 ? 'Too many attempts. Try later' : 'Wrong passcode');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) {
        final p = Prefs.i;
        final mq = MediaQuery.of(context);
        return SettingsScaffold(
          title: 'Lock Screen',
          children: <Widget>[
            Center(
              child: Container(
                width: 230,
                height: 498,
                margin: const EdgeInsets.only(bottom: 22),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(34), border: Border.all(color: Colors.white38, width: 2)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: FittedBox(
                    fit: BoxFit.fill,
                    child: SizedBox(
                      width: 390,
                      height: 844,
                      child: MediaQuery(
                        data: mq.copyWith(size: const Size(390, 844), padding: const EdgeInsets.fromLTRB(0, 40, 0, 16)),
                        child: LockScreen(key: _key, preview: true, apps: widget.apps, onUnlocked: () {}),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SettingsGroup(title: 'General', footer: 'The lock screen is a mock lock for the launcher. It does not replace Android\'s real lock screen.', children: <Widget>[
              SettingsSwitch(title: 'Show on launch', subtitle: 'Display it when ExclipseOS opens', icon: Icons.lock_rounded, iconColor: const Color(0xFF5E5CE6), value: p.lockEnabled, onChanged: (v) => p.lockEnabled = v),
              SettingsSwitch(title: 'Fingerprint', subtitle: 'Tap the sensor icon to unlock', icon: Icons.fingerprint_rounded, value: p.lockFingerprint, onChanged: (v) => p.lockFingerprint = v),
              SettingsSwitch(title: 'Swipe up to unlock', value: p.lockSwipe, onChanged: (v) => p.lockSwipe = v),
              SettingsSwitch(title: 'Notifications', value: p.lockNotifs, onChanged: (v) => p.lockNotifs = v),
              SettingsSwitch(title: 'Shortcuts and smart action', subtitle: 'Torch, media pill, camera', value: p.lockShortcuts, onChanged: (v) => p.lockShortcuts = v),
            ]),
            SettingsGroup(
              title: 'Passcode',
              footer: 'Stored as a salted, 20,000-round PBKDF2 hash in Android Keystore-backed storage, never as plain text. Five wrong tries lock it with growing delays. Fingerprint (mock) or the passcode unlocks the launcher. This protects the ExclipseOS lock screen only, not Android itself.',
              children: <Widget>[
                FutureBuilder<bool>(
                  future: LockPasscode.i.has(),
                  builder: (context, snap) {
                    final has = snap.data == true;
                    return Column(children: <Widget>[
                      SettingsTile(title: has ? 'Change passcode' : 'Set a passcode', subtitle: has ? 'Passcode is on' : 'Off. Swipe up or fingerprint unlocks directly', icon: Icons.password_rounded, iconColor: const Color(0xFF34C759), onTap: () => _setPasscode(has)),
                      if (has) SettingsTile(title: 'Remove passcode', icon: Icons.no_encryption_gmailerrorred_rounded, iconColor: const Color(0xFFFF453A), onTap: _removePasscode),
                    ]);
                  },
                ),
              ],
            ),
            SettingsGroup(title: 'Clock', children: <Widget>[
              SettingsChoice<LockClockStyle>(
                title: 'Style',
                value: p.lockClock,
                options: const <LockClockStyle, String>{LockClockStyle.glass: 'Glass', LockClockStyle.wide: 'Wide', LockClockStyle.minimal: 'Minimal', LockClockStyle.bold: 'Bold', LockClockStyle.analog: 'Analog'},
                onChanged: (v) => p.lockClock = v,
              ),
              SettingsSlider(title: 'Size', value: p.lockClockSize, min: .6, max: 1.25, display: '${(p.lockClockSize * 100).round()}%', onChanged: (v) => p.lockClockSize = v),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
                child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
                  const Text('Colour', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                  for (final c in const <int>[0xFF5EC8FF, 0xFF7CFFB2, 0xFFFF7AA8, 0xFFFFB86B, 0xFFB38CFF, 0xFFFFFFFF, 0xFFFFE066])
                    GestureDetector(
                      onTap: () => p.lockClockColor = c,
                      child: Container(width: 32, height: 32, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: p.lockClockColor == c ? Colors.white : Colors.white24, width: p.lockClockColor == c ? 3 : 1))),
                    ),
                ]),
              ),
              SettingsSwitch(title: 'Liquid glass clock', subtitle: p.lockClock == LockClockStyle.glass ? 'Translucent digits that blur and bend the wallpaper' : 'Applies to the Glass style', value: p.lockGlass, onChanged: (v) => p.lockGlass = v),
              SettingsSwitch(title: 'Show date', value: p.lockShowDate, onChanged: (v) => p.lockShowDate = v),
            ]),
            SettingsGroup(title: 'Lock widgets', footer: 'Choose up to three. They sit under the clock.', children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                  for (final k in kLockWidgetKinds)
                    FilterChip(
                      selected: p.lockWidgets.contains(k),
                      label: Text(k == 'yearprogress' ? 'Year' : k[0].toUpperCase() + k.substring(1)),
                      onSelected: (on) {
                        final l = List<String>.from(p.lockWidgets);
                        if (on) {
                          if (l.length < 3) l.add(k);
                        } else {
                          l.remove(k);
                        }
                        p.lockWidgets = l;
                      },
                    ),
                ]),
              ),
            ]),
            SettingsGroup(title: 'Unlock animation', children: <Widget>[
              SettingsChoice<UnlockAnim>(
                title: 'Style',
                subtitle: 'Tap one to preview it above',
                value: p.lockAnim,
                options: <UnlockAnim, String>{for (final a in UnlockAnim.values) a: unlockAnimLabel(a)},
                onChanged: (v) {
                  p.lockAnim = v;
                  _key.currentState?.play(v);
                },
              ),
              SettingsTile(title: 'Replay', icon: Icons.play_arrow_rounded, iconColor: const Color(0xFF34C759), onTap: () => _key.currentState?.play(p.lockAnim)),
            ]),
          ],
        );
      },
    );
  }
}
