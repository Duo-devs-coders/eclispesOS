import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'security_models.dart';
import 'security_store.dart';

class HiddenAppsScreen extends StatefulWidget {
  const HiddenAppsScreen({
    super.key,
    required this.apps,
  });

  final List<dynamic> apps;

  @override
  State<HiddenAppsScreen> createState() => _HiddenAppsScreenState();
}


class ProtectedHiddenAppsScreen extends StatefulWidget {
  const ProtectedHiddenAppsScreen({
    super.key,
    required this.apps,
  });

  final List<dynamic> apps;

  @override
  State<ProtectedHiddenAppsScreen> createState() =>
      _ProtectedHiddenAppsScreenState();
}


class _ProtectedHiddenAppsScreenState
    extends State<ProtectedHiddenAppsScreen> {
  final auth = LocalAuthentication();
  bool unlocked = false;
  bool busy = true;
  LauncherSecurityConfig config = const LauncherSecurityConfig();
  String? error;

  @override
  void initState() {
    super.initState();
    _loadAndAuthenticate();
  }

  Future<void> _loadAndAuthenticate() async {
    config = await LauncherSecurityStore.instance.load();
    await _authenticate();
  }

  Future<void> _authenticate() async {
    setState(() {
      busy = true;
      error = null;
    });

    if (config.biometricEnabled) {
      try {
        final ok = await auth.authenticate(
          localizedReason: 'Authenticate to view Hidden Apps',
          biometricOnly: true,
          persistAcrossBackgrounding: true,
        );
        if (ok && mounted) {
          setState(() {
            unlocked = true;
            busy = false;
          });
          return;
        }
      } catch (_) {
        // Fall through to the separate ExclipseOS password.
      }
    }

    if (config.passwordEnabled) {
      if (!mounted) return;
      setState(() => busy = false);
      await _passwordDialog();
      return;
    }

    if (mounted) {
      setState(() {
        busy = false;
        error = 'Enable ExclipseOS biometrics or password protection first.';
      });
    }
  }

  Future<void> _passwordDialog() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('ExclipseOS Password'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
          decoration: const InputDecoration(
            hintText: 'Enter password',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (value == null) {
      if (mounted) setState(() => busy = false);
      return;
    }

    final ok = await LauncherSecurityStore.instance.verifyPassword(value);
    if (!mounted) return;
    setState(() {
      unlocked = ok;
      busy = false;
      error = ok ? null : 'Incorrect ExclipseOS password';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const Scaffold(
        backgroundColor: Color(0xFF070707),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!unlocked) {
      return Scaffold(
        backgroundColor: const Color(0xFF070707),
        appBar: AppBar(
          title: const Text('Hidden Apps'),
          backgroundColor: Colors.transparent,
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null) Text(error!),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _authenticate,
                child: const Text('Authenticate to continue'),
              ),
            ],
          ),
        ),
      );
    }
    return HiddenAppsScreen(apps: widget.apps);
  }
}

class _HiddenAppsScreenState extends State<HiddenAppsScreen> {
  final store = LauncherSecurityStore.instance;
  final selected = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await store.load();
    selected.addAll(c.hiddenApps);
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final c = await store.load();
    await store.save(c.copyWith(hiddenApps: selected.toList()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF070707),
        appBar: AppBar(
          title: const Text('Hidden Apps'),
          backgroundColor: Colors.transparent,
        ),
        body: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: widget.apps.length,
          itemBuilder: (_, i) {
            final app = widget.apps[i];
            final packageName = app.packageName.toString();
            return Card(
              color: Colors.white.withAlpha(10),
              child: CheckboxListTile(
                value: selected.contains(packageName),
                title: Text(app.name.toString()),
                secondary: app.icon != null
                    ? Image.memory(app.icon, width: 44, height: 44)
                    : const Icon(Icons.apps),
                onChanged: (v) async {
                  setState(() {
                    if (v == true) {
                      selected.add(packageName);
                    } else {
                      selected.remove(packageName);
                    }
                  });
                  await _save();
                },
              ),
            );
          },
        ),
      );
}

class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({
    super.key,
    required this.apps,
  });

  final List<dynamic> apps;

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  final store = LauncherSecurityStore.instance;
  LauncherSecurityConfig config = const LauncherSecurityConfig();
  final password = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await store.load();
    if (mounted) setState(() => config = c);
  }

  Future<void> _save(LauncherSecurityConfig c) async {
    await store.save(c);
    if (mounted) setState(() => config = c);
  }

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF070707),
        appBar: AppBar(
          title: const Text('ExclipseOS Security'),
          backgroundColor: Colors.transparent,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SwitchListTile(
              title: const Text('Launcher lock'),
              subtitle: const Text('Show ExclipseOS security after boot'),
              value: config.enabled,
              onChanged: (v) => _save(config.copyWith(enabled: v)),
            ),
            SwitchListTile(
              title: const Text('Password unlock'),
              subtitle: const Text('Use a separate ExclipseOS password'),
              value: config.passwordEnabled,
              onChanged: (v) => _save(config.copyWith(passwordEnabled: v)),
            ),
            if (config.passwordEnabled)
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New ExclipseOS password',
                ),
                onSubmitted: (v) async {
                  if (v.length >= 4) {
                    await store.setPassword(v);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Password saved')),
                      );
                    }
                  }
                },
              ),
            const SizedBox(height: 12),
            SwitchListTile(
              title: const Text('Biometric unlock'),
              subtitle: const Text('Use Android fingerprint or face'),
              value: config.biometricEnabled,
              onChanged: (v) => _save(config.copyWith(biometricEnabled: v)),
            ),
            ListTile(
              title: const Text('Unlock method'),
              subtitle: Text(config.unlockMethod.name),
              onTap: () async {
                final value = await showModalBottomSheet<UnlockMethod>(
                  context: context,
                  builder: (_) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: UnlockMethod.values
                        .map(
                          (m) => ListTile(
                            title: Text(m.name),
                            onTap: () => Navigator.pop(context, m),
                          ),
                        )
                        .toList(),
                  ),
                );
                if (value != null) {
                  await _save(config.copyWith(unlockMethod: value));
                }
              },
            ),
            ListTile(
              title: const Text('Fingerprint sensor style'),
              subtitle: Text(config.fingerprintLocation.name),
              onTap: () async {
                final value =
                    await showModalBottomSheet<FingerprintLocation>(
                  context: context,
                  builder: (_) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: FingerprintLocation.values
                        .map(
                          (m) => ListTile(
                            title: Text(m.name),
                            onTap: () => Navigator.pop(context, m),
                          ),
                        )
                        .toList(),
                  ),
                );
                if (value != null) {
                  await _save(
                    config.copyWith(fingerprintLocation: value),
                  );
                }
              },
            ),
            _stylePicker<FingerprintAnimationStyle>(
              title: 'Fingerprint animation',
              value: config.fingerprintStyle,
              values: FingerprintAnimationStyle.values,
              onChanged: (v) =>
                  _save(config.copyWith(fingerprintStyle: v)),
            ),
            _stylePicker<FaceAnimationStyle>(
              title: 'Face ID-style animation',
              value: config.faceStyle,
              values: FaceAnimationStyle.values,
              onChanged: (v) => _save(config.copyWith(faceStyle: v)),
            ),
            _stylePicker<PasswordAnimationStyle>(
              title: 'Password animation',
              value: config.passwordStyle,
              values: PasswordAnimationStyle.values,
              onChanged: (v) => _save(config.copyWith(passwordStyle: v)),
            ),
            ListTile(
              title: const Text('Boot animation'),
              subtitle: Text(config.bootAnimation.name),
              onTap: () => _save(
                config.copyWith(
                  bootAnimation: BootAnimationStyle.values[
                    (config.bootAnimation.index + 1) % BootAnimationStyle.values.length
                  ],
                ),
              ),
            ),
            const Divider(height: 28),
            ListTile(
              leading: const Icon(Icons.visibility_off_rounded),
              title: const Text('Hidden apps'),
              subtitle: const Text('Choose apps to remove from the drawer'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProtectedHiddenAppsScreen(apps: widget.apps),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'There are 6 fingerprint styles, 6 face-ID-inspired styles, '
              'and 6 password styles. The selected fingerprint location '
              'changes the visual sensor placement.',
              style: TextStyle(color: Colors.white.withAlpha(150)),
            ),
          ],
        ),
      );

  Widget _stylePicker<T extends Enum>({
    required String title,
    required T value,
    required List<T> values,
    required Future<void> Function(T) onChanged,
  }) =>
      ListTile(
        title: Text(title),
        subtitle: Text(value.name),
        onTap: () async {
          final chosen = await showModalBottomSheet<T>(
            context: context,
            builder: (_) => ListView(
              shrinkWrap: true,
              children: values
                  .map(
                    (v) => ListTile(
                      title: Text(v.name),
                      onTap: () => Navigator.pop(context, v),
                    ),
                  )
                  .toList(),
            ),
          );
          if (chosen != null) await onChanged(chosen);
        },
      );
}
