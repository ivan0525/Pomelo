import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/models/proxy_models.dart';
import 'package:pomelo/core/models/settings_models.dart';
import 'package:pomelo/desktop/desktop_components.dart';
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
  final isZh = settings.locale == AppLocalePreference.zh;

  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        locale: isZh ? const Locale('zh', 'CN') : const Locale('en', 'US'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: PomeloTheme.build(Brightness.light, isChinese: isZh),
        darkTheme: PomeloTheme.build(Brightness.dark, isChinese: isZh),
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
      expect(find.text('Global'), findsWidgets);
      expect(find.text('Direct'), findsWidgets);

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
        await tester.tap(find.text(label).first);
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

  testWidgets(
    'DesktopShell Chinese UI uses immersive caption tooltips, custom popovers, and toggle pill instead of Checkbox',
    (WidgetTester tester) async {
      await _pumpDesktopShell(
        tester,
        size: const Size(1080, 720),
        settings: const AppSettings(locale: AppLocalePreference.zh),
        themeMode: ThemeMode.light,
      );

      // Immersive titlebar caption tooltips are localized
      expect(find.byTooltip('最小化'), findsOneWidget);
      expect(find.byTooltip('最大化'), findsOneWidget);
      expect(find.byTooltip('关闭'), findsOneWidget);

      // Mode capsule displays Chinese without appended English "Rule"
      expect(find.text('规则 Rule'), findsNothing);

      // Logs tab: DesktopSelect & DesktopTogglePill, zero Material Checkbox/DropdownButton
      await tester.tap(find.text('日志'));
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.byType(DesktopTogglePill), findsOneWidget);
      expect(find.text('全部'), findsOneWidget);

      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.text('WARNING'), findsOneWidget);
      await tester.tap(find.text('WARNING'));
      await tester.pumpAndSettle();
      expect(find.text('WARNING'), findsOneWidget);

      // Toggle auto-scroll pill
      await tester.tap(find.text('自动滚动'));
      await tester.pumpAndSettle();

      // Profiles tab: DesktopMenuButton instead of PopupMenuButton ("Show menu")
      await tester.tap(find.text('订阅'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Show menu'), findsNothing);
      await tester.tap(find.text('导入订阅'));
      await tester.pumpAndSettle();
      expect(find.text('从链接导入'), findsWidgets);
      expect(find.text('导入本地文件'), findsWidgets);
      expect(find.text('粘贴节点/YAML'), findsOneWidget);
      // Dismiss popover
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Settings tab: DesktopSelect without stray arrow glyph
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.text('跟随系统 ▾'), findsNothing);
      expect(find.text('本地混合代理端口'), findsOneWidget);
      expect(find.byType(DesktopSelect<ThemePreference>), findsOneWidget);
      expect(find.byType(DesktopSelect<AppLocalePreference>), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Sidebar uses official app icon, maintains steady full-row hover without flicker, and Liquid Glass mode control supports click and drag',
    (WidgetTester tester) async {
      await _pumpDesktopShell(
        tester,
        size: const Size(1080, 720),
        settings: const AppSettings(locale: AppLocalePreference.zh),
        themeMode: ThemeMode.light,
      );

      // Official Pomelo icon asset in top-left brand header (no fake bolt icon)
      final brandIconFinder = find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/images/pomelo_icon.png',
      );
      expect(brandIconFinder, findsOneWidget);
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget); // only sidebar Connect nav item

      // Verify full-row hover across padding, icon-text gap, and right empty space
      final proxiesLabel = find.text('节点');
      final navAnimatedContainerFinder = find
          .ancestor(of: proxiesLabel, matching: find.byType(AnimatedContainer))
          .first;
      final itemRect = tester.getRect(navAnimatedContainerFinder);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      // Sample points across padding, icon-text gap, top edge, and right blank area
      final probePoints = <Offset>[
        Offset(itemRect.left + 3, itemRect.center.dy),
        Offset(itemRect.left + 32, itemRect.center.dy),
        Offset(itemRect.center.dx, itemRect.top + 3),
        Offset(itemRect.right - 8, itemRect.center.dy),
      ];
      for (final point in probePoints) {
        await gesture.moveTo(point);
        await tester.pump(const Duration(milliseconds: 160));
        final container = tester.widget<AnimatedContainer>(
          navAnimatedContainerFinder,
        );
        final decoration = container.decoration as BoxDecoration?;
        expect(decoration?.color, isNotNull);
        expect(decoration!.color!.a, greaterThan(0.04));
      }

      // Leaving the row smoothly clears hover alpha back to 0 while keeping same ink RGB
      await gesture.moveTo(const Offset(500, 10));
      await tester.pump(const Duration(milliseconds: 160));
      final exited = tester.widget<AnimatedContainer>(
        navAnimatedContainerFinder,
      );
      final exitedColor = (exited.decoration as BoxDecoration).color!;
      expect(exitedColor.a, equals(0.0));
      expect(exitedColor.toARGB32() & 0x00FFFFFF, equals(0x000F172A));

      // Liquid Glass mode control: verify BackdropFilter layers and click + drag switching
      final modeControl = find.byType(DesktopLiquidModeControl);
      expect(modeControl, findsOneWidget);
      expect(
        find.descendant(
          of: modeControl,
          matching: find.byType(BackdropFilter),
        ),
        findsNWidgets(2),
      );

      final modeRect = tester.getRect(modeControl);
      // Click middle segment ("全局")
      await tester.tapAt(modeRect.center);
      await tester.pumpAndSettle();
      final containerScope = ProviderScope.containerOf(
        tester.element(modeControl),
      );
      expect(containerScope.read(settingsProvider).mode, ProxyMode.global);

      // Drag from middle ("全局") to right segment ("直连")
      await tester.dragFrom(modeRect.center, Offset(modeRect.width / 3, 0));
      await tester.pumpAndSettle();
      expect(containerScope.read(settingsProvider).mode, ProxyMode.direct);

      // Flush PomeloToast auto-dismiss timer cleanly before teardown
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
