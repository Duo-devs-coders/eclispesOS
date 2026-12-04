import 'package:flutter/material.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import '../lock/lock_passcode.dart';
import '../lock/lock_screen.dart';
import '../lock/passcode_setup.dart';
import '../lock/scan_effects.dart';
import 'settings_ui.dart';

class LockSettingsPage extends StatefulWidget {
  const LockSettingsPage({super.key, required this.apps});
  final List<LauncherApp> apps;
  @override
  State<LockSettingsPage> createState() => _LockSettingsPageState();
}

class _LockSettingsPageState extends State<LockSettingsPage> {
  final LockController _ctl = LockController();

  Future<void> _flow(PasscodeMode m, String done) async {
    final ok = await Navigator.of(context).push<bool>(PageRouteBuilder<bool>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => PasscodeSetupPage(mode: m),
      transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
    ));
    if (ok == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    }
  }

  Future<void> _setPasscode(bool has) => _flow(has ? PasscodeMode.change : PasscodeMode.set, 'Passcode saved');
  Future<void> _removePasscode() => _flow(PasscodeMode.remove, 'Passcode removed');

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
                        child: LockScreen(controller: _ctl, preview: true, apps: widget.apps, onUnlocked: () {}),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SettingsGroup(title: 'Layout', footer: 'Tip: double-tap or long-press the preview above to open it full-screen. On the real lock screen, long-press an empty spot. Drag the clock, date, widgets and notifications anywhere; the fingerprint and shortcuts stay fixed.', children: <Widget>[
              SettingsTile(
                title: 'Edit layout',
                subtitle: 'Move things with your finger',
                icon: Icons.open_with_rounded,
                iconColor: const Color(0xFF0A84FF),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (ctx) => Scaffold(
                    backgroundColor: Colors.black,
                    body: LockScreen(preview: true, startEditing: true, apps: widget.apps, onUnlocked: () {}, onEditDone: () => Navigator.of(ctx).pop()),
                  ),
                )),
              ),
            ]),
            SettingsGroup(title: 'General', footer: 'The lock screen is a mock lock for the launcher. It does not replace Android\'s real lock screen.', children: <Widget>[
              SettingsSwitch(title: 'Show on launch', subtitle: 'Display it when ExclipseOS opens', icon: Icons.lock_rounded, iconColor: const Color(0xFF5E5CE6), value: p.lockEnabled, onChanged: (v) => p.lockEnabled = v),
              SettingsSwitch(title: 'Fingerprint', subtitle: 'Press and hold the sensor to unlock', icon: Icons.fingerprint_rounded, value: p.lockFingerprint, onChanged: (v) => p.lockFingerprint = v),
              if (p.lockFingerprint) SettingsSlider(title: 'Hold to unlock', value: p.lockHoldMs.toDouble(), min: 0, max: 2000, divisions: 20, display: p.lockHoldMs == 0 ? 'Instant' : '${(p.lockHoldMs / 1000).toStringAsFixed(1)} s', onChanged: (v) => p.lockHoldMs = v.round()),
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
              SettingsChoice<String>(
                title: 'Font',
                value: p.lockFont,
                options: const <String, String>{'sans-serif': 'Default', 'sans-serif-light': 'Light', 'sans-serif-condensed': 'Condensed', 'serif': 'Serif', 'monospace': 'Mono', 'casual': 'Casual', 'cursive': 'Script'},
                onChanged: (v) => p.lockFont = v,
              ),
              SettingsSwitch(title: 'Auto clock position', subtitle: 'Off lets you place the clock anywhere', value: p.lockClockY < 0, onChanged: (v) => p.lockClockY = v ? -1 : .18),
              if (p.lockClockY >= 0) ...<Widget>[
                SettingsSlider(title: 'Clock left / right', value: p.lockClockX, min: -1, max: 1, display: p.lockClockX.toStringAsFixed(2), onChanged: (v) => p.lockClockX = v),
                SettingsSlider(title: 'Clock up / down', value: p.lockClockY, min: 0, max: .75, display: '${(p.lockClockY * 100).round()}%', onChanged: (v) => p.lockClockY = v),
              ],
              SettingsSwitch(title: 'Show date', value: p.lockShowDate, onChanged: (v) => p.lockShowDate = v),
            ]),
            if (p.lockShowDate)
              SettingsGroup(title: 'Date', children: <Widget>[
                SettingsSlider(title: 'Size', value: p.lockDateSize, min: 11, max: 34, display: '${p.lockDateSize.round()}', onChanged: (v) => p.lockDateSize = v),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
                  child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
                    const Text('Colour', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                    for (final c in const <int>[0xFFFFFFFF, 0xFF5EC8FF, 0xFF7CFFB2, 0xFFFF7AA8, 0xFFFFB86B, 0xFFB38CFF, 0xFFFFE066])
                      GestureDetector(
                        onTap: () => p.lockDateColor = c,
                        child: Container(width: 32, height: 32, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: p.lockDateColor == c ? Colors.white : Colors.white24, width: p.lockDateColor == c ? 3 : 1))),
                      ),
                  ]),
                ),
                SettingsSwitch(title: 'Auto date position', subtitle: 'Sits just above the clock', value: p.lockDateY < 0, onChanged: (v) => p.lockDateY = v ? -1 : .1),
                if (p.lockDateY >= 0) ...<Widget>[
                  SettingsSlider(title: 'Date left / right', value: p.lockDateX, min: -1, max: 1, display: p.lockDateX.toStringAsFixed(2), onChanged: (v) => p.lockDateX = v),
                  SettingsSlider(title: 'Date up / down', value: p.lockDateY, min: 0, max: .8, display: '${(p.lockDateY * 100).round()}%', onChanged: (v) => p.lockDateY = v),
                ],
              ]),
            SettingsGroup(title: 'Sizes & behaviour', children: <Widget>[
              SettingsSlider(title: 'Fingerprint & shortcuts size', value: p.lockUiScale, min: .5, max: 1.2, display: '${(p.lockUiScale * 100).round()}%', onChanged: (v) => p.lockUiScale = v),
              SettingsSlider(title: 'Notification size', value: p.lockNotifScale, min: .5, max: 1.1, display: '${(p.lockNotifScale * 100).round()}%', onChanged: (v) => p.lockNotifScale = v),
              SettingsSwitch(title: 'Lock when screen turns off', subtitle: 'Show this lock screen every time you wake the phone', value: p.lockOnScreenOff, onChanged: (v) => p.lockOnScreenOff = v),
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
              for (var i = 1; i < p.lockWidgets.length; i++)
                SettingsTile(
                  title: 'Move ${p.lockWidgets[i] == 'yearprogress' ? 'year' : p.lockWidgets[i]} earlier',
                  icon: Icons.swap_horiz_rounded,
                  onTap: () {
                    final l = List<String>.from(p.lockWidgets);
                    final x = l.removeAt(i);
                    l.insert(i - 1, x);
                    p.lockWidgets = l;
                  },
                ),
              SettingsSwitch(title: 'Auto position', subtitle: 'Sits right under the clock, never on top of it', value: p.lockWidgetsAuto, onChanged: (v) => p.lockWidgetsAuto = v),
              if (!p.lockWidgetsAuto) SettingsSlider(title: 'Vertical position', value: p.lockWidgetsY, min: .15, max: .85, onChanged: (v) => p.lockWidgetsY = v),
              SettingsSlider(title: 'Widget height', value: p.lockWidgetsH, min: 64, max: 150, onChanged: (v) => p.lockWidgetsH = v),
              SettingsSlider(title: 'Spacing', value: p.lockWidgetsGap, min: 0, max: 20, onChanged: (v) => p.lockWidgetsGap = v),
            ]),
            SettingsGroup(title: 'Fingerprint effect', footer: 'Plays while you hold the fingerprint. Let go early and it fades out; hold for the full time and it unlocks.', children: <Widget>[
              for (final e in ScanEffect.values)
                SettingsTile(
                  title: scanEffectLabel(e),
                  icon: Icons.auto_awesome_rounded,
                  iconColor: scanEffectColor(e),
                  trailing: p.lockScan == e ? const Icon(Icons.check_rounded) : null,
                  onTap: () {
                    p.lockScan = e;
                    _ctl.scan(e);
                  },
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
                  _ctl.play(v);
                },
              ),
              SettingsTile(title: 'Replay', icon: Icons.play_arrow_rounded, iconColor: const Color(0xFF34C759), onTap: () => _ctl.play(p.lockAnim)),
            ]),
          ],
        );
      },
    );
  }
}
