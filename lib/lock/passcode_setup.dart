import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../launcher/ui/wallpaper.dart';
import 'lock_passcode.dart';
import 'passcode_ui.dart';

enum PasscodeMode { set, change, remove }

/// Full-screen designed flow: [verify current] → new → confirm.
class PasscodeSetupPage extends StatefulWidget {
  const PasscodeSetupPage({super.key, required this.mode});
  final PasscodeMode mode;
  @override
  State<PasscodeSetupPage> createState() => _PasscodeSetupPageState();
}

enum _Phase { verify, fresh, confirm }

class _PasscodeSetupPageState extends State<PasscodeSetupPage> {
  late _Phase _phase = widget.mode == PasscodeMode.set ? _Phase.fresh : _Phase.verify;
  String _first = '';
  String _note = '';

  Future<PadResult> _submit(String pin) async {
    switch (_phase) {
      case _Phase.verify:
        if (await LockPasscode.i.verify(pin)) return const PadResult(true);
        final lock = await LockPasscode.i.lockedFor();
        final left = await LockPasscode.i.triesLeft();
        return PadResult(false, lock > 0 ? 'Too many attempts' : 'Wrong passcode · $left tries left', lock);
      case _Phase.fresh:
        _first = pin;
        return const PadResult(true);
      case _Phase.confirm:
        if (pin != _first) return const PadResult(false, 'Codes did not match');
        await LockPasscode.i.set(pin);
        return const PadResult(true);
    }
  }

  Future<void> _done() async {
    switch (_phase) {
      case _Phase.verify:
        if (widget.mode == PasscodeMode.remove) {
          await LockPasscode.i.remove();
          if (mounted) Navigator.of(context).pop(true);
        } else {
          setState(() => _phase = _Phase.fresh);
        }
      case _Phase.fresh:
        setState(() {
          _phase = _Phase.confirm;
          _note = '';
        });
      case _Phase.confirm:
        if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final (title, sub) = switch (_phase) {
      _Phase.verify => (widget.mode == PasscodeMode.remove ? 'Remove passcode' : 'Current passcode', 'Enter it to continue'),
      _Phase.fresh => ('New passcode', '4 to 6 digits'),
      _Phase.confirm => ('Confirm passcode', 'Enter it once more'),
    };
    final step = switch (_phase) { _Phase.verify => 0, _Phase.fresh => 1, _Phase.confirm => 2 };
    final steps = widget.mode == PasscodeMode.set ? 2 : (widget.mode == PasscodeMode.remove ? 1 : 3);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: <Widget>[
        const WallpaperLayer(),
        ClipRect(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26), child: Container(color: Colors.black.withAlpha(120)))),
        Padding(
          padding: EdgeInsets.fromLTRB(0, pad.top + 14, 0, pad.bottom + 14),
          child: Column(children: <Widget>[
            Row(children: <Widget>[
              IconButton(onPressed: () => Navigator.of(context).pop(false), icon: const Icon(Icons.close_rounded, color: Colors.white)),
              const Spacer(),
              Row(children: <Widget>[
                for (var k = 0; k < steps; k++)
                  AnimatedContainer(duration: const Duration(milliseconds: 250), margin: const EdgeInsets.symmetric(horizontal: 3), width: k == (steps == 2 && widget.mode == PasscodeMode.set ? step - 1 : (steps == 1 ? 0 : step)) ? 22 : 8, height: 8, decoration: BoxDecoration(color: Colors.white.withAlpha(k == (steps == 2 && widget.mode == PasscodeMode.set ? step - 1 : (steps == 1 ? 0 : step)) ? 230 : 70), borderRadius: BorderRadius.circular(4))),
              ]),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
            const SizedBox(height: 40),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween<Offset>(begin: const Offset(.12, 0), end: Offset.zero).animate(a), child: c)),
                child: PasscodePad(
                  key: ValueKey<_Phase>(_phase),
                  title: title,
                  subtitle: sub,
                  message: _note,
                  onSubmit: _submit,
                  onDone: _done,
                  lockProbe: _phase == _Phase.verify ? LockPasscode.i.lockedFor : null,
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
