import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/native.dart';
import 'core/prefs.dart';
import 'glass/glass_engine.dart';
import 'launcher/home_shell.dart';
import 'onboarding/onboarding.dart';
import 'security/security_gate.dart';
import 'theme/exclipse_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // a one-frame layout hiccup must never flash a red/grey error screen over the launcher
  ErrorWidget.builder = (details) => const SizedBox.shrink();
  await Prefs.i.load();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  // Start loading the glass shader and the app list in parallel.
  final shader = GlassEngine.init();
  final apps = await Native.listApps();
  await shader;
  runApp(ExclipseOS(apps: apps));
}

class ExclipseOS extends StatelessWidget {
  const ExclipseOS({super.key, required this.apps});
  final List<LauncherApp> apps;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'ExclipseOS',
        theme: ExclipseTheme.build(Prefs.i),
        home: Prefs.i.onboarded
            ? LauncherSecurityGate(child: HomeShell(apps: apps))
            : const OnboardingScreen(),
      ),
    );
  }
}
