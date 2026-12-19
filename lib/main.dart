import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/models/settings_models.dart';
import 'l10n/app_strings.dart';
import 'pages/pomelo_shell.dart';
import 'state/pomelo_providers.dart';
import 'theme/pomelo_theme.dart';
import 'widgets/liquid_glass.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LiquidGlassShader.ensureLoaded();
  if (Platform.isAndroid) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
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
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            effectiveDark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
    );

    final platformLocale =
        WidgetsBinding.instance.platformDispatcher.locale;
    final resolvedStrings = AppStrings.resolve(settings.locale, platformLocale);
    final isChinese = !resolvedStrings.isEn;
    final appLocale = switch (settings.locale) {
      AppLocalePreference.zh => const Locale('zh', 'CN'),
      AppLocalePreference.en => const Locale('en', 'US'),
      AppLocalePreference.system =>
        isChinese ? const Locale('zh', 'CN') : const Locale('en', 'US'),
    };

    return MaterialApp(
      title: 'Pomelo',
      debugShowCheckedModeBanner: false,
      locale: appLocale,
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: PomeloTheme.build(Brightness.light, isChinese: isChinese),
      darkTheme: PomeloTheme.build(Brightness.dark, isChinese: isChinese),
      themeMode: themeMode,
      home: const PomeloShell(),
    );
  }
}
