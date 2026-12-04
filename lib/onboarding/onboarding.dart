import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/haptics.dart';
import '../core/native.dart';
import '../core/prefs.dart';
import '../launcher/ui/app_icon.dart';

/// First-run flow. The background is a total solar eclipse that the moon slowly covers as you
/// swipe through the pages. It is a single cheap CustomPainter (gradients only, no blur).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with SingleTickerProviderStateMixin {
  static const int _n = 5;
  final PageController _pc = PageController();
  final ValueNotifier<double> _page = ValueNotifier<double>(0);
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  bool _notif = false;
  bool _home = false;

  @override
  void initState() {
    super.initState();
    _pc.addListener(() {
      if (_pc.hasClients && _pc.position.haveDimensions) _page.value = _pc.page ?? 0;
    });
    _check();
  }

  Future<void> _check() async {
    final n = await Native.notificationAccess();
    final h = await Native.isDefaultHome();
    if (mounted) setState(() {
      _notif = n;
      _home = h;
    });
  }

  @override
  void dispose() {
    _pc.dispose();
    _page.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _next() {
    Haptic.tap();
    if (_pc.page != null && _pc.page! >= _n - 1 - .01) return;
    _pc.nextPage(duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
  }

  void _finish() {
    Haptic.medium();
    Prefs.i.onboarded = true;
  }

  @override
  Widget build(BuildContext context) {
    final accent = Color(Prefs.i.ccAccent);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: <Widget>[
        RepaintBoundary(
          child: CustomPaint(painter: _EclipsePainter(_page, _pulse, accent, _n - 1)),
        ),
        PageView(
          controller: _pc,
          physics: const BouncingScrollPhysics(),
          children: <Widget>[
            _Page(index: 0, page: _page, title: 'Welcome to\nExclipseOS', body: 'A launcher that bends light.\nSwipe to set it up in under a minute.', child: const SizedBox.shrink()),
            _Page(index: 1, page: _page, title: 'Make it yours', body: 'Pick an icon shape and an accent colour. You can change both any time.', child: _style(accent)),
            _Page(index: 2, page: _page, title: 'Liquid glass', body: 'Real refraction on supported phones. The launcher lowers it by itself if things get slow.', child: _glass(accent)),
            _Page(index: 3, page: _page, title: 'Run smooth', body: 'Choose how much polish you want. Lite turns off blur and shadows for older phones.', child: _perf(accent)),
            _Page(
              index: 4,
              page: _page,
              title: 'Almost there',
              body: 'Two optional permissions unlock the best parts.',
              child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                _Perm(icon: Icons.notifications_active_rounded, title: 'Notification access', sub: 'Dynamic island, lock screen, media', done: _notif, accent: accent, onTap: () async {
                  await Native.openNotificationAccess();
                }),
                const SizedBox(height: 10),
                _Perm(icon: Icons.home_rounded, title: 'Default launcher', sub: 'Home button opens ExclipseOS', done: _home, accent: accent, onTap: () async {
                  await Native.openHomeSettings();
                }),
              ]),
            ),
          ],
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 22),
              child: Row(children: <Widget>[
                ValueListenableBuilder<double>(
                  valueListenable: _page,
                  builder: (context, v, _) => Row(children: <Widget>[
                    for (var i = 0; i < _n; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.only(right: 6),
                        width: (v.round() == i) ? 22 : 7,
                        height: 7,
                        decoration: BoxDecoration(color: (v.round() == i) ? accent : Colors.white24, borderRadius: BorderRadius.circular(4)),
                      ),
                  ]),
                ),
                const Spacer(),
                ValueListenableBuilder<double>(
                  valueListenable: _page,
                  builder: (context, v, _) {
                    final last = v > _n - 1.5;
                    return GestureDetector(
                      onTap: last ? _finish : _next,
                      onLongPress: _finish,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        width: last ? 196 : 64,
                        height: 64,
                        decoration: BoxDecoration(color: last ? accent : Colors.white.withAlpha(28), borderRadius: BorderRadius.circular(32)),
                        child: Stack(alignment: Alignment.center, children: <Widget>[
                          if (!last) SizedBox(width: 64, height: 64, child: CircularProgressIndicator(value: ((v + 1) / _n).clamp(0.0, 1.0).toDouble(), strokeWidth: 3, color: accent, backgroundColor: Colors.white12)),
                          if (last) const Text('Enter ExclipseOS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5)) else const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                        ]),
                      ),
                    );
                  },
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _chip(String label, bool on, Color accent, VoidCallback t) => GestureDetector(
        onTap: () {
          Haptic.tap();
          t();
          setState(() {});
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(color: on ? accent : Colors.white.withAlpha(24), borderRadius: BorderRadius.circular(22), border: Border.all(color: on ? Colors.white : Colors.white24, width: on ? 1.6 : 1)),
          child: Text(label, style: TextStyle(color: Colors.white, fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
        ),
      );

  Widget _style(Color accent) {
    final p = Prefs.i;
    const sw = <int>[0xFF0A84FF, 0xFF30D158, 0xFFFF9F0A, 0xFFFF453A, 0xFFBF5AF2, 0xFFFF375F];
    return Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: <Widget>[
        for (final s in IconShape.values)
          GestureDetector(
            onTap: () {
              Haptic.tap();
              p.iconShape = s;
              setState(() {});
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.white.withAlpha(p.iconShape == s ? 34 : 14), borderRadius: BorderRadius.circular(22), border: Border.all(color: p.iconShape == s ? accent : Colors.white12, width: p.iconShape == s ? 2 : 1)),
              child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                Container(
                  width: 54,
                  height: 54,
                  decoration: ShapeDecoration(shape: iconShapeBorder(s, 54), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[accent, Color.lerp(accent, Colors.black, .45)!])),
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 24),
                ),
                const SizedBox(height: 6),
                Text(s.name[0].toUpperCase() + s.name.substring(1), style: TextStyle(color: Colors.white.withAlpha(p.iconShape == s ? 255 : 160), fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 22),
      Wrap(spacing: 14, runSpacing: 12, alignment: WrapAlignment.center, children: <Widget>[
        for (final c in sw)
          GestureDetector(
            onTap: () {
              Haptic.tap();
              p.ccAccent = c;
              setState(() {});
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: p.ccAccent == c ? 44 : 36,
              height: p.ccAccent == c ? 44 : 36,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c), border: Border.all(color: Colors.white, width: p.ccAccent == c ? 3 : 0)),
            ),
          ),
      ]),
    ]);
  }

  Widget _glass(Color accent) {
    final p = Prefs.i;
    return Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: <Widget>[
      _chip('Light', p.glassTier == GlassTier.light, accent, () => p.glassTier = GlassTier.light),
      _chip('Medium', p.glassTier == GlassTier.medium, accent, () => p.glassTier = GlassTier.medium),
      _chip('Ultra', p.glassTier == GlassTier.ultra, accent, () => p.glassTier = GlassTier.ultra),
    ]);
  }

  Widget _perf(Color accent) {
    final p = Prefs.i;
    Widget card(String t, String s, IconData i, bool on, VoidCallback f) => GestureDetector(
          onTap: () {
            Haptic.tap();
            f();
            setState(() {});
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: on ? accent.withAlpha(70) : Colors.white.withAlpha(20), borderRadius: BorderRadius.circular(22), border: Border.all(color: on ? accent : Colors.white24, width: on ? 2 : 1)),
            child: Row(children: <Widget>[
              Icon(i, color: Colors.white, size: 28),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 2),
                Text(s, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ])),
              if (on) const Icon(Icons.check_circle_rounded, color: Colors.white),
            ]),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
      card('Beautiful', 'Glass, blur, shadows and full animation', Icons.auto_awesome_rounded, !p.perfMode, () {
        p.perfMode = false;
        p.autoLite = false;
      }),
      const SizedBox(height: 12),
      card('Lite', 'Fastest. Best for low-end phones', Icons.bolt_rounded, p.perfMode, () => p.perfMode = true),
    ]);
  }
}

class _Perm extends StatelessWidget {
  const _Perm({required this.icon, required this.title, required this.sub, required this.done, required this.accent, required this.onTap});
  final IconData icon;
  final String title;
  final String sub;
  final bool done;
  final Color accent;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white.withAlpha(22), borderRadius: BorderRadius.circular(22), border: Border.all(color: done ? accent : Colors.white24)),
        child: Row(children: <Widget>[
          Icon(icon, color: Colors.white, size: 26),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5)),
            Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          ])),
          Text(done ? 'On' : 'Allow', style: TextStyle(color: done ? accent : Colors.white, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.index, required this.page, required this.title, required this.body, required this.child});
  final int index;
  final ValueNotifier<double> page;
  final String title;
  final String body;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: page,
      builder: (context, pv, _) {
        final d = (index - pv).clamp(-1.0, 1.0).toDouble();
        final vis = (1 - d.abs()).clamp(0.0, 1.0).toDouble();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 0, 26, 104),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Opacity(
                opacity: vis,
                child: Transform.translate(
                  offset: Offset(d * 90, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    Text('0${index + 1} / 05', style: TextStyle(color: Colors.white.withAlpha(110), fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 3)),
                    const SizedBox(height: 10),
                    ShaderMask(
                      shaderCallback: (r) => const LinearGradient(colors: <Color>[Colors.white, Color(0xFFB9C8FF)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(r),
                      child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 42, height: 1.02, fontWeight: FontWeight.w900, letterSpacing: -1.6)),
                    ),
                    const SizedBox(height: 14),
                    Text(body, style: const TextStyle(color: Colors.white70, fontSize: 15.5, height: 1.4)),
                  ]),
                ),
              ),
              const SizedBox(height: 26),
              Opacity(opacity: vis, child: Transform.translate(offset: Offset(d * 200, 0), child: Center(child: child))),
            ]),
          ),
        );
      },
    );
  }
}

class _EclipsePainter extends CustomPainter {
  _EclipsePainter(this.page, this.pulse, this.accent, this.last) : super(repaint: Listenable.merge(<Listenable>[page, pulse]));
  final ValueNotifier<double> page;
  final Animation<double> pulse;
  final Color accent;
  final int last;

  static final List<Offset> _stars = List<Offset>.generate(70, (i) {
    final r = math.Random(i * 7919 + 13);
    return Offset(r.nextDouble(), r.nextDouble() * .62);
  });

  @override
  void paint(Canvas canvas, Size s) {
    final t = (page.value / last).clamp(0.0, 1.0).toDouble();
    final e = Curves.easeInOutCubic.transform(t);
    final c = Offset(s.width / 2, s.height * .3);
    final r = s.width * .2;
    final sp = Paint()..color = Colors.white;
    final tw = pulse.value * math.pi * 2;
    for (var i = 0; i < _stars.length; i++) {
      final o = _stars[i];
      sp.color = Colors.white.withAlpha((90 + 80 * math.sin(tw * 2 + i)).round().clamp(0, 255));
      canvas.drawCircle(Offset(o.dx * s.width, o.dy * s.height), i % 5 == 0 ? 1.6 : 1, sp);
    }
    // faint orbit rings with a travelling star
    for (var k = 1; k <= 3; k++) {
      final rr = r * (1.9 + k * .95);
      canvas.drawCircle(c, rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Colors.white.withAlpha(16 + 8 * k));
      final a = tw * (k.isEven ? -1 : 1) / (k + 1) + k * 2.1;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * rr, 2.2, Paint()..color = Colors.white.withAlpha(150));
    }
    // sun glow (grows into a corona as the moon covers it)
    final glow = r * (2.2 + 1.6 * e + .12 * math.sin(tw));
    canvas.drawCircle(c, glow, Paint()..shader = RadialGradient(colors: <Color>[Color.lerp(const Color(0xFFFFE9B0), accent, e)!.withAlpha(235), accent.withAlpha((120 * e).round()), Colors.transparent], stops: const <double>[.3, .55, 1]).createShader(Rect.fromCircle(center: c, radius: glow)));
    // corona rays, only near totality
    if (e > .35) {
      final rp = Paint()
        ..color = Colors.white.withAlpha((120 * ((e - .35) / .65)).round().clamp(0, 255))
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 40; i++) {
        final a = i / 40 * math.pi * 2;
        final len = r * (.35 + .5 * (.5 + .5 * math.sin(i * 2.3 + tw * 2)));
        canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r * 1.04), c + Offset(math.cos(a), math.sin(a)) * (r * 1.04 + len), rp);
      }
    }
    // sun disc
    canvas.drawCircle(c, r, Paint()..color = Color.lerp(const Color(0xFFFFF4D6), Colors.white, e)!);
    // moon slides in from the right
    final mx = c.dx + (1 - e) * r * 2.6;
    canvas.drawCircle(Offset(mx, c.dy + (1 - e) * r * .25), r * 1.02, Paint()..color = const Color(0xFF020203));
    // diamond-ring flash just before totality
    final fl = math.max(0.0, 1 - ((e - .92).abs() / .08));
    if (fl > 0) canvas.drawCircle(c + Offset(r * .95, -r * .3), 6 + 26 * fl, Paint()..color = Colors.white.withAlpha((230 * fl).round()));
  }

  @override
  bool shouldRepaint(_EclipsePainter o) => o.accent != accent;
}
