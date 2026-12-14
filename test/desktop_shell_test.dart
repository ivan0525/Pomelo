import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/models/settings_models.dart';
import 'package:pomelo/desktop/views/desktop_settings_view.dart';
import 'package:pomelo/pages/desktop_shell.dart';
import 'package:pomelo/state/pomelo_providers.dart';
import 'package:pomelo/theme/pomelo_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpDesktopShell(
  WidgetTester tester, {
  required Size size,
  required AppSettings settings,
  required ThemeMode themeMode,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  SharedPreferences.setMockInitialValues({
    'pomelo.settings.v1': jsonEncode(settings.toJson()),
  });
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        theme: PomeloTheme.build(Brightness.light),
        darkTheme: PomeloTheme.build(Brightness.dark),
        themeMode: themeMode,
        home: DesktopShell(onDeepLinkReceived: (_) {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'DesktopShell renders all 7 macOS-aligned views in English Light mode without overflow',
    (WidgetTester tester) async {
      await _pumpDesktopShell(
        tester,
        size: const Size(1080, 720),
        settings: const AppSettings(locale: AppLocalePreference.en),
        themeMode: ThemeMode.light,
      );

      expect(find.text('Monitor'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      expect(find.text('Tap to Connect'), findsOneWidget);
      expect(find.text('Rule'), findsWidgets);
      expect(find.text('Global'), findsOneWidget);
      expect(find.text('Direct'), findsOneWidget);

      await tester.tap(find.text('Proxies'));
      await tester.pumpAndSettle();
      expect(find.text('Test All'), findsOneWidget);
      expect(find.text('Default Order'), findsOneWidget);
      expect(find.text('Lowest Latency'), findsOneWidget);

      await tester.tap(find.text('Profiles'));
      await tester.pumpAndSettle();
      expect(find.text('Import'), findsOneWidget);
      expect(find.text('No profiles yet'), findsOneWidget);

      await tester.tap(find.text('Connections'));
      await tester.pumpAndSettle();
      expect(find.text('Newest'), findsOneWidget);
      expect(find.text('Traffic'), findsOneWidget);
      expect(find.text('Close All'), findsOneWidget);

      await tester.tap(find.text('Logs'));
      await tester.pumpAndSettle();
      expect(find.text('Auto-scroll'), findsOneWidget);
      expect(find.text('Pause'), findsOneWidget);
      expect(find.byTooltip('Copy All'), findsOneWidget);
      expect(find.byTooltip('Clear'), findsOneWidget);

      await tester.tap(find.text('Rules'));
      await tester.pumpAndSettle();
      expect(find.text('Update GeoIP / GeoSite Now'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('NETWORK & ROUTING'), findsOneWidget);
      expect(find.text('CORE ENGINE & DNS'), findsOneWidget);
      expect(find.text('APPEARANCE & LANGUAGE'), findsOneWidget);
      expect(find.text('WINDOWS INTEGRATION'), findsOneWidget);
      expect(find.text('ABOUT & UPDATES'), findsOneWidget);

      final settingsScrollable = find
          .descendant(
            of: find.byType(DesktopSettingsView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Pomelo for Windows'),
        300,
        scrollable: settingsScrollable,
      );
      expect(find.text('Pomelo for Windows'), findsOneWidget);
      expect(find.textContaining('Core mihomo'), findsOneWidget);

      await tester.tap(find.text('Connect').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DesktopShell renders Chinese Dark mode cleanly at minimum window size 800x600',
    (WidgetTester tester) async {
      await _pumpDesktopShell(
        tester,
        size: const Size(800, 600),
        settings: const AppSettings(
          locale: AppLocalePreference.zh,
          theme: ThemePreference.dark,
        ),
        themeMode: ThemeMode.dark,
      );

      expect(find.text('监控'), findsOneWidget);
      expect(find.text('系统'), findsOneWidget);
      expect(find.text('点击连接'), findsOneWidget);

      for (final label in ['节点', '订阅', '日志', '规则', '设置']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      expect(find.text('网络与路由'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DesktopShell renders English Light mode cleanly at 800x600 without overflow',
    (WidgetTester tester) async {
      await _pumpDesktopShell(
        tester,
        size: const Size(800, 600),
        settings: const AppSettings(locale: AppLocalePreference.en),
        themeMode: ThemeMode.light,
      );

      for (final label in [
        'Proxies',
        'Profiles',
        'Connections',
        'Logs',
        'Rules',
        'Settings',
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      expect(find.text('NETWORK & ROUTING'), findsOneWidget);
    },
  );

  testWidgets(
    'DesktopShell disposes cleanly while inspecting telemetry on Logs tab',
    (WidgetTester tester) async {
      await _pumpDesktopShell(
        tester,
        size: const Size(1080, 720),
        settings: const AppSettings(locale: AppLocalePreference.en),
        themeMode: ThemeMode.light,
      );

      await tester.tap(find.text('Logs'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
