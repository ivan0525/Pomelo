import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/models/settings_models.dart';
import 'pages/pomelo_shell.dart';
import 'state/pomelo_providers.dart';
import 'theme/pomelo_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const PomeloApp(),
    ),
  );
}

class PomeloApp extends ConsumerWidget {
  const PomeloApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final themeMode = switch (settings.theme) {
      ThemePreference.light => ThemeMode.light,
      ThemePreference.dark => ThemeMode.dark,
      ThemePreference.system => ThemeMode.system,
    };

    final platformDark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;
    final effectiveDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system && platformDark);

    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            effectiveDark ? Brightness.light : Brightness.dark,
        statusBarBrightness:
            effectiveDark ? Brightness.dark : Brightness.light,
      ),
    );

    return MaterialApp(
      title: 'Pomelo',
      debugShowCheckedModeBanner: false,
      theme: PomeloTheme.build(Brightness.light),
      darkTheme: PomeloTheme.build(Brightness.dark),
      themeMode: themeMode,
      home: const PomeloShell(),
    );
  }
}
