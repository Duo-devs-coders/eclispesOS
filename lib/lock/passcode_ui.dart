import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/haptics.dart';

class PadResult {
  const PadResult(this.ok, [this.message = '', this.lockSeconds = 0]);
  final bool ok;
  final String message;
  final int lockSeconds;
}

/// Designed passcode keypad: pop-in dots, glass keys with press feedback,
/// shake + red flash on failure, green flash on success, and lockout countdown.
class PasscodePad extends StatefulWidget {
  const PasscodePad({
    super.key,
    required this.title,
    required this.onSubmit,
    required this.onDone,
    this.subtitle = '',
    this.message = '',
    this.onCancel,
    this.lockProbe,
    this.minLen = 4,
    this.maxLen = 6,
    this.accent = const Color(0xFF7CFFB2),
  });

  final String title;
  final String subtitle;
  final String message;
  final Future<PadResult> Function(String pin) onSubmit;
  final VoidCallback onDone;
  final VoidCallback? onCancel;
  final Future<int> Function()? lockProbe;
  final int minLen;
  final int maxLen;
  final Color accent;

  @override
  State<PasscodePad> createState() => _PasscodePadState();
}

class _PasscodePadState extends State<PasscodePad> with SingleTickerProviderStateMixin {
  String _pin = '';
  late String _msg = widget.message;
  int _lock = 0;
  bool _busy = false;
  bool _good = false;
  bool _bad = false;
  Timer? _timer;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 460));

  @override
  void initState() {
    super.initState();
    widget.lockProbe?.call().then((v) {
      if (mounted && v > 0) _startLock(v);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shake.dispose();
    super.dispose();
  }

  void _startLock(int secs) {
    _timer?.cancel();
    setState(() => _lock = secs);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _lock = math.max(0, _lock - 1));
      if (_lock == 0) {
        t.cancel();
        setState(() => _msg = '');
      }
    });
  }

  Future<void> _submit() async {
    if (_busy || _pin.length < widget.minLen || _lock > 0) return;
    _busy = true;
    final r = await widget.onSubmit(_pin);
    _busy = false;
    if (!mounted) return;
    if (r.ok) {
      Haptic.medium();
      setState(() => _good = true);
      await Future<void>.delayed(const Duration(milliseconds: 360));
      if (mounted) widget.onDone();
      return;
    }
    Haptic.medium();
    _shake.forward(from: 0);
    setState(() {
      _bad = true;
      _msg = r.message;
    });
    if (r.lockSeconds > 0) _startLock(r.lockSeconds);
    await Future<void>.delayed(const Duration(milliseconds: 460));
    if (mounted) {
      setState(() {
        _pin = '';
        _bad = false;
      });
    }
  }

  void _press(String d) {
    if (_lock > 0 || _busy || _good || _pin.length >= widget.maxLen) return;
    Haptic.tap();
    setState(() {
      _pin += d;
      if (_lock == 0) _msg = '';
    });
    if (_pin.length == widget.maxLen) _submit();
  }

  void _back() {
    if (_pin.isEmpty || _busy || _good) return;
    Haptic.light();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final locked = _lock > 0;
    final dotColor = _good ? widget.accent : (_bad ? const Color(0xFFFF5A52) : Colors.white);
    final canOk = _pin.length >= widget.minLen && _pin.length < widget.maxLen;
    return DefaultTextStyle(
      style: const TextStyle(color: Colors.white, decoration: TextDecoration.none),
      child: Column(children: <Widget>[
        Text(widget.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.3)),
        if (widget.subtitle.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.subtitle, style: TextStyle(fontSize: 14, color: Colors.white.withAlpha(150)))),
        const SizedBox(height: 26),
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) => Transform.translate(offset: Offset(math.sin(_shake.value * math.pi * 7) * 14 * (1 - _shake.value), 0), child: child),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
            for (var k = 0; k < widget.maxLen; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutBack,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: k < _pin.length ? 17 : 13,
                height: k < _pin.length ? 17 : 13,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: k < _pin.length ? dotColor : Colors.white.withAlpha(26),
                  border: Border.all(color: k < _pin.length ? dotColor : Colors.white38, width: 1.2),
                  boxShadow: k < _pin.length ? <BoxShadow>[BoxShadow(color: dotColor.withAlpha(120), blurRadius: 10)] : null,
                ),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        SizedBox(height: 22, child: Text(locked ? 'Locked. Try again in ${_lock}s' : _msg, style: TextStyle(fontSize: 14, color: locked || _bad ? const Color(0xFFFF8A80) : Colors.white70))),
        const Spacer(),
        Opacity(
          opacity: locked ? .4 : 1,
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            for (final row in const <List<String>>[<String>['1', '2', '3'], <String>['4', '5', '6'], <String>['7', '8', '9']])
              Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[for (final k in row) _Key(label: k, onTap: () => _press(k))])),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                _Key(icon: canOk ? Icons.check_rounded : null, accent: canOk, onTap: canOk ? _submit : null),
                _Key(label: '0', onTap: () => _press('0')),
                _Key(icon: Icons.backspace_outlined, flat: true, onTap: _back),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        if (widget.onCancel != null) GestureDetector(onTap: widget.onCancel, child: const Padding(padding: EdgeInsets.all(12), child: Text('Cancel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)))),
      ]),
    );
  }
}

class _Key extends StatefulWidget {
  const _Key({this.label, this.icon, this.onTap, this.flat = false, this.accent = false});
  final String? label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool flat;
  final bool accent;
  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final empty = widget.label == null && widget.icon == null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? .88 : 1,
          duration: Duration(milliseconds: _down ? 70 : 220),
          curve: Curves.easeOutBack,
          child: Container(
            width: 78,
            height: 78,
            alignment: Alignment.center,
            decoration: empty || widget.flat
                ? null
                : BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Colors.white.withAlpha(_down ? 90 : 52), Colors.white.withAlpha(_down ? 40 : 16)]),
                    border: Border.all(color: widget.accent ? const Color(0xFF7CFFB2) : Colors.white.withAlpha(_down ? 140 : 70), width: 1),
                    boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withAlpha(40), blurRadius: 12, offset: const Offset(0, 4))],
                  ),
            child: widget.icon != null
                ? Icon(widget.icon, size: 28, color: widget.accent ? const Color(0xFF7CFFB2) : Colors.white.withAlpha(200))
                : (widget.label != null ? Text(widget.label!, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w300)) : null),
          ),
        ),
      ),
    );
  }
}
