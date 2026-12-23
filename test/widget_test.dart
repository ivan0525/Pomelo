import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/models/proxy_models.dart';
import 'package:pomelo/core/models/settings_models.dart';
import 'package:pomelo/l10n/app_strings.dart';
import 'package:pomelo/main.dart';
import 'package:pomelo/state/pomelo_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('PomeloApp renders English UI cleanly and switches tabs',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'pomelo.settings.v1': jsonEncode(
        const AppSettings(locale: AppLocalePreference.en).toJson(),
      ),
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const PomeloApp(),
      ),
    );
    await tester.pumpAndSettle();

    if (Platform.isWindows) {
      expect(find.text('Connect'), findsWidgets);
      expect(find.text('Proxies'), findsOneWidget);
      expect(find.text('Profiles'), findsOneWidget);
      expect(find.text('Connections'), findsOneWidget);
      expect(find.text('Logs'), findsOneWidget);
      expect(find.text('Rules'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Tap to Connect'), findsOneWidget);

      await tester.tap(find.text('Proxies'));
      await tester.pumpAndSettle();
      expect(find.text('Test All'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('TUN Virtual NIC'), findsOneWidget);
      expect(find.text('NETWORK & ROUTING'), findsOneWidget);
      return;
    }

    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Proxies'), findsOneWidget);
    expect(find.text('Profiles'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Tap to Connect'), findsOneWidget);

    await tester.tap(find.text('Proxies'));
    await tester.pumpAndSettle();
    expect(find.text('No profiles or nodes'), findsOneWidget);
    expect(find.text('Import Profile'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('NETWORK & TUNNEL'), findsNothing);
    expect(find.text('Basic'), findsOneWidget);
    expect(find.text('Advanced'), findsOneWidget);
    expect(find.text('TUN Virtual NIC'), findsOneWidget);

    await tester.tap(find.text('Advanced'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'About'));
    await tester.pumpAndSettle();
    expect(find.text('Pomelo'), findsOneWidget);
    expect(find.text('mihomo v1.19.34'), findsOneWidget);
    expect(find.text('Open-Source Licenses'), findsOneWidget);
  });

  testWidgets('PomeloApp renders Chinese UI cleanly and switches tabs',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'pomelo.settings.v1': jsonEncode(
        const AppSettings(locale: AppLocalePreference.zh).toJson(),
      ),
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const PomeloApp(),
      ),
    );
    await tester.pumpAndSettle();

    if (Platform.isWindows) {
      expect(find.text('连接').evaluate().length, greaterThanOrEqualTo(2));
      expect(find.text('节点'), findsOneWidget);
      expect(find.text('订阅'), findsOneWidget);
      expect(find.text('日志'), findsOneWidget);
      expect(find.text('规则'), findsWidgets);
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('点击连接'), findsOneWidget);

      await tester.tap(find.text('节点'));
      await tester.pumpAndSettle();
      expect(find.text('全部测速'), findsOneWidget);

      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.text('TUN 虚拟网卡模式'), findsOneWidget);
      return;
    }

    expect(find.text('连接'), findsOneWidget);
    expect(find.text('节点'), findsOneWidget);
    expect(find.text('订阅'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('点击连接'), findsOneWidget);

    await tester.tap(find.text('节点'));
    await tester.pumpAndSettle();
    expect(find.text('代理节点'), findsOneWidget);

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('网络与接管'), findsNothing);
    expect(find.text('TUN 虚拟网卡模式'), findsOneWidget);
  });

  test('AppStrings localizes Clash strategy groups in English without altering leaf nodes', () {
    final en = AppStrings.resolve(AppLocalePreference.en, const Locale('en'));
    expect(en.localizeGroupName('🚀 节点选择'), '🚀 Proxy Select');
    expect(en.localizeGroupName('♻️ 自动选择'), '♻️ Auto Select');
    expect(en.localizeGroupName('🔯 故障转移'), '🔯 Fallback');
    expect(en.localizeGroupName('🎯 全球直连'), '🎯 Direct');
    expect(en.localizeGroupName('🐟 漏网之鱼'), '🐟 Final');
    expect(en.localizeGroupName('SG-WS-443'), 'SG-WS-443');

    final zh = AppStrings.resolve(AppLocalePreference.zh, const Locale('en'));
    expect(zh.localizeGroupName('🚀 节点选择'), '🚀 节点选择');
  });

  test('PomeloRuntimeState.highlightedGroupName resolves single active group', () {
    const empty = PomeloRuntimeState();
    expect(empty.highlightedGroupName, isNull);

    const proxies = <String, ProxyNode>{
      '🚀 节点选择': ProxyNode(
        name: '🚀 节点选择',
        type: 'Selector',
        now: '♻️ 自动选择',
        all: ['♻️ 自动选择', 'nodeA'],
      ),
      '♻️ 自动选择': ProxyNode(
        name: '♻️ 自动选择',
        type: 'URLTest',
        now: 'nodeA',
        all: ['nodeA'],
      ),
      'nodeA': ProxyNode(name: 'nodeA', type: 'vless'),
    };

    const withActive = PomeloRuntimeState(
      proxies: proxies,
      groupOrder: ['🚀 节点选择', '♻️ 自动选择'],
      activeGroupName: '🚀 节点选择',
    );
    expect(withActive.highlightedGroupName, '🚀 节点选择');

    const fallbackToChainLeaf = PomeloRuntimeState(
      proxies: proxies,
      groupOrder: ['🚀 节点选择', '♻️ 自动选择'],
      activeGroupName: null,
    );
    expect(fallbackToChainLeaf.highlightedGroupName, '♻️ 自动选择');
    expect(fallbackToChainLeaf.activeLeafNodeName, 'nodeA');

    const withSelected = PomeloRuntimeState(
      proxies: proxies,
      groupOrder: ['🚀 节点选择', '♻️ 自动选择'],
      selectedNodeName: 'nodeB',
    );
    expect(withSelected.activeLeafNodeName, 'nodeB');

    const directOnly = PomeloRuntimeState(
      proxies: {
        '🚀 节点选择': ProxyNode(
          name: '🚀 节点选择',
          type: 'Selector',
          now: 'DIRECT',
          all: ['DIRECT'],
        ),
        'DIRECT': ProxyNode(name: 'DIRECT', type: 'Direct'),
      },
      groupOrder: ['🚀 节点选择'],
    );
    expect(directOnly.activeLeafNodeName, isNull);
  });

  test('PomeloController.isRealLeafNode filters out Mihomo built-in virtual outbounds', () {
    expect(
      PomeloController.isRealLeafNode(
        const ProxyNode(name: 'DIRECT', type: 'Direct'),
      ),
      isFalse,
    );
    expect(
      PomeloController.isRealLeafNode(
        const ProxyNode(name: 'REJECT', type: 'Reject'),
      ),
      isFalse,
    );
    expect(
      PomeloController.isRealLeafNode(
        const ProxyNode(name: 'REJECT-DROP', type: 'RejectDrop'),
      ),
      isFalse,
    );
    expect(
      PomeloController.isRealLeafNode(
        const ProxyNode(name: 'PASS', type: 'Pass'),
      ),
      isFalse,
    );
    expect(
      PomeloController.isRealLeafNode(
        const ProxyNode(name: 'PASS-RULE', type: 'Pass'),
      ),
      isFalse,
    );
    expect(
      PomeloController.isRealLeafNode(
        const ProxyNode(name: 'COMPATIBLE', type: 'Compatible'),
      ),
      isFalse,
    );
    expect(
      PomeloController.isRealLeafNode(
        const ProxyNode(name: 'freedom2026', type: 'vless'),
      ),
      isTrue,
    );
  });
}
