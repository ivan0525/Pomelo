import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/config/config_generator.dart';
import 'package:pomelo/core/models/settings_models.dart';
import 'package:pomelo/core/models/telemetry_models.dart';
import 'package:pomelo/core/services/adblock_rule_service.dart';
import 'package:pomelo/state/pomelo_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaml/yaml.dart';

const _sampleYaml = '''
proxies:
  - name: "HK-01"
    type: ss
    server: example.com
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "HK-01"
rules:
  - DOMAIN-SUFFIX,google.com,Proxy
  - MATCH,Proxy
''';

const _sampleYamlWithProviders = '''
rule-providers:
  custom_direct:
    type: http
    behavior: domain
    url: https://example.com/custom.yaml
    path: ./rulesets/custom.yaml
    interval: 3600
proxies:
  - name: "HK-01"
    type: ss
    server: example.com
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "HK-01"
rules:
  - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve
  - DOMAIN-SUFFIX,google.com,Proxy
  - MATCH,Proxy
''';

Uint8List _validMrsBytes([int length = 32]) {
  final bytes = Uint8List(length);
  bytes[0] = 0x28;
  bytes[1] = 0xB5;
  bytes[2] = 0x2F;
  bytes[3] = 0xFD;
  for (var i = 4; i < length; i++) {
    bytes[i] = i & 0xFF;
  }
  return bytes;
}

ConnectionItem _conn({
  required String id,
  required String host,
  required List<String> chains,
  required String rule,
  required String rulePayload,
}) {
  return ConnectionItem(
    id: id,
    metadata: ConnectionMetadata(
      network: 'tcp',
      type: 'HTTPS',
      sourceIP: '198.18.0.1',
      destinationIP: '1.2.3.4',
      sourcePort: '12345',
      destinationPort: '443',
      host: host,
    ),
    upload: 0,
    download: 0,
    start: DateTime(2026, 1, 1),
    chains: chains,
    rule: rule,
    rulePayload: rulePayload,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AdBlockConfig & AppSettings serialization', () {
    test('AppSettings.fromJson stays backwards compatible when adBlock is absent', () {
      final legacyJson = <String, dynamic>{
        'theme': 'dark',
        'locale': 'en',
        'mode': 'rule',
        'tunEnabled': true,
        'bypassLan': true,
      };
      final settings = AppSettings.fromJson(legacyJson);
      expect(settings.theme, ThemePreference.dark);
      expect(settings.adBlock, const AdBlockConfig());
      expect(settings.adBlock.enabled, isFalse);
      expect(settings.adBlock.preset, AdBlockPreset.balanced);
      expect(settings.adBlock.allowlist, isEmpty);
      expect(settings.adBlock.rejectAction, AdBlockRejectAction.reject);
    });

    test('AppSettings roundtrips adBlock configuration', () {
      const original = AppSettings(
        adBlock: AdBlockConfig(
          enabled: true,
          preset: AdBlockPreset.strict,
          allowlist: ['example.com', 'ads.test.org'],
          rejectAction: AdBlockRejectAction.rejectDrop,
        ),
      );
      final restored = AppSettings.fromJson(original.toJson());
      expect(restored.adBlock, original.adBlock);
      expect(restored.adBlock.hashCode, original.adBlock.hashCode);
    });

    test('AdBlockConfig.normalizeDomain handles valid inputs and rejects invalid ones', () {
      expect(AdBlockConfig.normalizeDomain('Example.COM'), 'example.com');
      expect(
        AdBlockConfig.normalizeDomain('  https://Sub.Example.com:8443/path?a=1#frag  '),
        'sub.example.com',
      );
      expect(AdBlockConfig.normalizeDomain('http://ad.foo.bar/x'), 'ad.foo.bar');
      expect(AdBlockConfig.normalizeDomain('+.example.com'), 'example.com');
      expect(AdBlockConfig.normalizeDomain('*.example.com'), 'example.com');
      expect(AdBlockConfig.normalizeDomain('.example.com'), 'example.com');
      expect(AdBlockConfig.normalizeDomain('a-1.b-2.co'), 'a-1.b-2.co');

      expect(AdBlockConfig.normalizeDomain(''), isNull);
      expect(AdBlockConfig.normalizeDomain('   '), isNull);
      expect(AdBlockConfig.normalizeDomain('bad domain.com'), isNull);
      expect(AdBlockConfig.normalizeDomain('localhost'), isNull);
      expect(AdBlockConfig.normalizeDomain('..example.com'), isNull);
      expect(AdBlockConfig.normalizeDomain('example.com.'), isNull);
      expect(AdBlockConfig.normalizeDomain('a..b.com'), isNull);
      expect(AdBlockConfig.normalizeDomain('bad_char.com'), isNull);
      expect(AdBlockConfig.normalizeDomain('example.com:abc'), isNull);
      expect(AdBlockConfig.normalizeDomain('example.com:'), isNull);
    });

    test('AdBlockConfig.normalizeAllowlist deduplicates and filters invalid entries', () {
      final list = AdBlockConfig.normalizeAllowlist([
        ' https://Example.COM/foo ',
        '+.example.com',
        'invalid',
        '*.tracker.dev:443',
        'a..b.com',
        '.tracker.dev',
        'cdn.good.io',
      ]);
      expect(list, ['example.com', 'tracker.dev', 'cdn.good.io']);
    });
  });

  group('AdBlockRuleService', () {
    test('isValidMrsBinary checks zstd magic header and minimum length', () {
      expect(AdBlockRuleService.isValidMrsBinary(_validMrsBytes(16)), isTrue);
      expect(AdBlockRuleService.isValidMrsBinary(_validMrsBytes(64)), isTrue);
      expect(AdBlockRuleService.isValidMrsBinary(_validMrsBytes(15)), isFalse);
      expect(
        AdBlockRuleService.isValidMrsBinary(
          Uint8List.fromList('<html>404 not found</html>'.codeUnits),
        ),
        isFalse,
      );
    });

    test('ensureRuleSet falls back across mirrors, writes atomically, and reuses cache', () async {
      final tempDir = await Directory.systemTemp.createTemp('pomelo_adblock_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final attempted = <Uri>[];
      final expectedBytes = _validMrsBytes(48);

      final service = AdBlockRuleService(
        fetcher: (uri) async {
          attempted.add(uri);
          if (attempted.length == 1) {
            throw Exception('CDN mirror 1 timeout');
          }
          if (attempted.length == 2) {
            // Invalid non-zstd payload from mirror 2
            return Uint8List.fromList('not a zstd mrs payload'.codeUnits);
          }
          return expectedBytes;
        },
      );

      final file = await service.ensureRuleSet(tempDir, AdBlockPreset.balanced);
      expect(file.path, AdBlockRuleService.cachedFile(tempDir, AdBlockPreset.balanced).path);
      expect(await file.exists(), isTrue);
      expect(await File('${file.path}.tmp').exists(), isFalse);
      expect(await file.readAsBytes(), expectedBytes);
      expect(attempted.map((u) => u.toString()).toList(), AdBlockPreset.balanced.urls);
      expect(await AdBlockRuleService.hasValidCache(tempDir, AdBlockPreset.balanced), isTrue);

      // Second call reuses cache without invoking fetcher
      final cachedAgain = await service.ensureRuleSet(tempDir, AdBlockPreset.balanced);
      expect(cachedAgain.path, file.path);
      expect(attempted.length, 3);

      // forceRefresh re-invokes fetcher
      await service.ensureRuleSet(
        tempDir,
        AdBlockPreset.balanced,
        forceRefresh: true,
      );
      expect(attempted.length, 4);
    });

    test('ensureRuleSet throws AdBlockRuleException when all mirrors fail', () async {
      final tempDir = await Directory.systemTemp.createTemp('pomelo_adblock_fail_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final service = AdBlockRuleService(
        fetcher: (uri) async => throw Exception('offline'),
      );

      await expectLater(
        service.ensureRuleSet(tempDir, AdBlockPreset.strict),
        throwsA(isA<AdBlockRuleException>()),
      );
      expect(await AdBlockRuleService.hasValidCache(tempDir, AdBlockPreset.strict), isFalse);
    });
  });

  group('ConfigGenerator AdBlock injection', () {
    const generator = ConfigGenerator();

    test('leaves config untouched when AdBlock is disabled', () {
      final out = generator.generateRuntimeYaml(
        _sampleYaml,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:9090',
          controllerSecret: 'secret',
          settings: AppSettings(
            bypassLan: false,
            adBlock: AdBlockConfig(enabled: false),
          ),
        ),
      );
      final parsed = loadYaml(out) as YamlMap;
      expect(parsed.containsKey('rule-providers'), isFalse);
      final rules = (parsed['rules'] as YamlList).map((e) => e.toString()).toList();
      expect(rules.any((r) => r.contains('pomelo_adblock')), isFalse);
      expect(rules, ['DOMAIN-SUFFIX,google.com,Proxy', 'MATCH,Proxy']);
    });

    test('injects balanced AdBlock provider and rule after leading LAN CIDRs', () {
      final out = generator.generateRuntimeYaml(
        _sampleYaml,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:9090',
          controllerSecret: 'secret',
          settings: AppSettings(
            bypassLan: true,
            adBlock: AdBlockConfig(
              enabled: true,
              preset: AdBlockPreset.balanced,
            ),
          ),
        ),
      );
      expect(out, isNot(contains(r'\/')));
      final parsed = loadYaml(out) as YamlMap;
      final providers = parsed['rule-providers'] as YamlMap;
      expect(providers.containsKey('pomelo_adblock'), isTrue);
      expect(providers.containsKey('pomelo_adblock_allow'), isFalse);

      final adProvider = providers['pomelo_adblock'] as YamlMap;
      expect(adProvider['type'], 'http');
      expect(adProvider['behavior'], 'domain');
      expect(adProvider['format'], 'mrs');
      expect(adProvider['url'], AdBlockPreset.balanced.primaryUrl);
      expect(adProvider['path'], './rulesets/pomelo-adblock-balanced.mrs');
      expect(adProvider['interval'], 86400);

      final rules = (parsed['rules'] as YamlList).map((e) => e.toString()).toList();
      final adIdx = rules.indexOf('RULE-SET,pomelo_adblock,REJECT');
      expect(adIdx, 4);
      expect(rules[3], 'IP-CIDR,192.168.0.0/16,DIRECT,no-resolve');
      expect(adIdx, lessThan(rules.indexOf('DOMAIN-SUFFIX,google.com,Proxy')));
      expect(adIdx, lessThan(rules.indexOf('GEOIP,CN,DIRECT')));
      expect(adIdx, lessThan(rules.indexOf('MATCH,Proxy')));
    });

    test('injects AdBlock rule even when bypassLan is false', () {
      final out = generator.generateRuntimeYaml(
        _sampleYaml,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:9090',
          controllerSecret: 'secret',
          settings: AppSettings(
            bypassLan: false,
            adBlock: AdBlockConfig(enabled: true),
          ),
        ),
      );
      expect(out, isNot(contains(r'\/')));
      final parsed = loadYaml(out) as YamlMap;
      final rules = (parsed['rules'] as YamlList).map((e) => e.toString()).toList();
      expect(rules.first, 'RULE-SET,pomelo_adblock,REJECT');
      expect(rules[1], 'DOMAIN-SUFFIX,google.com,Proxy');
      expect(rules[2], 'MATCH,Proxy');
    });

    test('injects strict preset with inline allowlist, AND/NOT rule, preserves existing providers, and is idempotent', () {
      final out = generator.generateRuntimeYaml(
        _sampleYamlWithProviders,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:9090',
          controllerSecret: 'secret',
          settings: AppSettings(
            bypassLan: false,
            adBlock: AdBlockConfig(
              enabled: true,
              preset: AdBlockPreset.strict,
              allowlist: ['https://Good.Example.com/test', '+.trusted.org'],
              rejectAction: AdBlockRejectAction.rejectDrop,
            ),
          ),
        ),
      );
      expect(out, isNot(contains(r'\/')));
      final parsed = loadYaml(out) as YamlMap;
      final providers = parsed['rule-providers'] as YamlMap;
      expect(providers.containsKey('custom_direct'), isTrue);
      expect(providers['pomelo_adblock']['url'], AdBlockPreset.strict.primaryUrl);
      expect(providers['pomelo_adblock']['path'], './rulesets/pomelo-adblock-strict.mrs');

      final allowProvider = providers['pomelo_adblock_allow'] as YamlMap;
      expect(allowProvider['type'], 'inline');
      expect(allowProvider['behavior'], 'domain');
      expect(
        (allowProvider['payload'] as YamlList).map((e) => e.toString()).toList(),
        ['+.good.example.com', '+.trusted.org'],
      );

      final expectedRule =
          'AND,((RULE-SET,pomelo_adblock),(NOT,((RULE-SET,pomelo_adblock_allow)))),REJECT-DROP';
      final rules = (parsed['rules'] as YamlList).map((e) => e.toString()).toList();
      expect(rules[0], 'IP-CIDR,192.168.0.0/16,DIRECT,no-resolve');
      expect(rules[1], expectedRule);
      expect(rules[2], 'DOMAIN-SUFFIX,google.com,Proxy');

      // Re-running with empty allowlist must be idempotent and remove stale pomelo_adblock_allow
      final regenerated = generator.generateRuntimeYaml(
        out,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:9090',
          controllerSecret: 'secret',
          settings: AppSettings(
            bypassLan: false,
            adBlock: AdBlockConfig(
              enabled: true,
              preset: AdBlockPreset.balanced,
              allowlist: [],
            ),
          ),
        ),
      );
      expect(regenerated, isNot(contains(r'\/')));
      final parsedRegen = loadYaml(regenerated) as YamlMap;
      final regenProviders = parsedRegen['rule-providers'] as YamlMap;
      expect(regenProviders.containsKey('custom_direct'), isTrue);
      expect(regenProviders.containsKey('pomelo_adblock_allow'), isFalse);
      final regenRules =
          (parsedRegen['rules'] as YamlList).map((e) => e.toString()).toList();
      expect(
        regenRules.where((r) => r.contains('pomelo_adblock')).toList(),
        ['RULE-SET,pomelo_adblock,REJECT'],
      );
    });
  });

  group('PomeloController AdBlock connection tracking', () {
    test('isAdBlockConnection identifies REJECT/REJECT-DROP pomelo_adblock hits', () {
      expect(
        PomeloController.isAdBlockConnection(
          _conn(
            id: '1',
            host: 'ads.example.com',
            chains: ['REJECT'],
            rule: 'RuleSet',
            rulePayload: 'pomelo_adblock',
          ),
        ),
        isTrue,
      );
      expect(
        PomeloController.isAdBlockConnection(
          _conn(
            id: '2',
            host: 'track.example.com',
            chains: ['REJECT-DROP'],
            rule: 'AND',
            rulePayload:
                '((RULE-SET,pomelo_adblock),(NOT,((RULE-SET,pomelo_adblock_allow))))',
          ),
        ),
        isTrue,
      );
      expect(
        PomeloController.isAdBlockConnection(
          _conn(
            id: '3',
            host: 'ads.other.com',
            chains: ['REJECT'],
            rule: 'DomainSuffix',
            rulePayload: 'other.com',
          ),
        ),
        isFalse,
      );
      expect(
        PomeloController.isAdBlockConnection(
          _conn(
            id: '4',
            host: 'allowed.example.com',
            chains: ['Proxy', 'HK-01'],
            rule: 'RuleSet',
            rulePayload: 'pomelo_adblock',
          ),
        ),
        isFalse,
      );
    });

    test('recordConnectionsForAdBlock deduplicates IDs and caps recent domains at 30', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(pomeloControllerProvider.notifier);

      final batch = <ConnectionItem>[];
      for (var i = 0; i < 35; i++) {
        batch.add(
          _conn(
            id: 'conn-$i',
            host: 'ad$i.example.com',
            chains: ['REJECT'],
            rule: 'RuleSet',
            rulePayload: 'pomelo_adblock',
          ),
        );
      }
      ctrl.recordConnectionsForAdBlock(batch);
      // Replay same IDs -> count must not increase
      ctrl.recordConnectionsForAdBlock(batch);

      final state = container.read(pomeloControllerProvider);
      expect(state.adBlockBlockedCount, 35);
      expect(state.recentBlockedDomains.length, 30);
      expect(state.recentBlockedDomains.first, 'ad34.example.com');
    });
  });
}
