import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repo.dart';
import 'receipt/llm_engine.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/profile_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
// The project's publishable key (sb_publishable_...) or legacy anon key.
const _supabaseKey = String.fromEnvironment('SUPABASE_KEY', defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'));

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isNotEmpty) {
    await Supabase.initialize(url: _supabaseUrl, publishableKey: _supabaseKey);
  }
  runApp(const HatilyApp());
}

class HatilyApp extends StatefulWidget {
  const HatilyApp({super.key});

  @override
  State<HatilyApp> createState() => _HatilyAppState();
}

class _HatilyAppState extends State<HatilyApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Free the receipt model's RAM as soon as the app leaves the screen, so
    // the OS is less likely to kill it in the background.
    _lifecycle = AppLifecycleListener(onHide: LocalLlm.instance.unload);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hatily',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      // The design is light; keep it that way even when the phone is in dark mode.
      themeMode: ThemeMode.light,
      // On wide screens (desktop browsers) keep the app a comfortable reading
      // width instead of stretching buttons and lists edge to edge.
      builder: (context, child) => ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Material(elevation: 2, child: child),
          ),
        ),
      ),
      home: _supabaseUrl.isEmpty ? const _MissingConfig() : const _Startup(),
    );
  }
}

/// Signs in anonymously and, the first time, asks for a name and avatar.
class _Startup extends StatefulWidget {
  const _Startup();

  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  late Future<bool> _needsProfile = _start();

  Future<bool> _start() async {
    await repo.ensureSignedIn();
    repo.startProfileSync();
    final me = await repo.myProfile();
    return me.displayName == 'Friend';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _needsProfile,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const EmptyState(
                      icon: Icons.wifi_off_rounded,
                      title: "Couldn't connect",
                      message: 'Check your internet connection, then try again.',
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: SelectableText(
                        'Details: ${snap.error}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    FilledButton(
                      onPressed: () => setState(() => _needsProfile = _start()),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        return snap.data! ? const ProfileScreen(firstTime: true) : const HomeScreen();
      },
    );
  }
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: EmptyState(
      icon: Icons.settings_rounded,
      title: 'Supabase is not configured',
      message: 'Run with --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=... (see README).',
    ),
  );
}
