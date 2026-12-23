import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/config/config_generator.dart';
import 'package:pomelo/core/models/proxy_models.dart';
import 'package:pomelo/core/models/settings_models.dart';
import 'package:yaml/yaml.dart';

const _sampleSubscription = '''
mixed-port: 7890
allow-lan: true
external-controller: 0.0.0.0:9090
secret: leaked-default
mode: direct
proxies:
  - name: "HK-01"
    type: ss
    server: example.com
    port: 443
    cipher: aes-128-gcm
    password: pass
  - name: "JP-01"
    type: trojan
    server: jp.example.com
    port: 443
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "HK-01"
      - "JP-01"
rules:
  - MATCH,Proxy
''';

void main() {
  const generator = ConfigGenerator();

  group('ConfigGenerator', () {
    test('validates valid subscription and counts nodes & groups', () {
      final result = generator.validateRawYaml(_sampleSubscription);
      expect(result.isValid, isTrue);
      expect(result.nodeCount, 2);
      expect(result.groupCount, 1);
    });

    test('rejects empty or non-Clash YAML', () {
      expect(generator.validateRawYaml('').isValid, isFalse);
      expect(generator.validateRawYaml('hello: world').isValid, isFalse);
    });

    test('overrides controller, security, TUN, DNS, and bypass LAN rules', () {
      final runtimeYaml = generator.generateRuntimeYaml(
        _sampleSubscription,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:24567',
          controllerSecret: 'random-strong-secret',
          settings: AppSettings(
            mode: ProxyMode.rule,
            tunEnabled: true,
            bypassLan: true,
            geoAutoUpdate: true,
          ),
          tunFileDescriptor: 42,
          lowMemoryMode: true,
        ),
      );

      final parsed = loadYaml(runtimeYaml) as YamlMap;
      expect(runtimeYaml, isNot(contains(r'\/')));
      expect(parsed['external-controller'], '127.0.0.1:24567');
      expect(parsed['secret'], 'random-strong-secret');
      expect(parsed['allow-lan'], isFalse);
      expect(parsed['mode'], 'rule');
      expect(parsed['tcp-concurrent'], isTrue);
      expect(parsed['find-process-mode'], 'off');
      expect(parsed['geodata-loader'], 'memconservative');
      expect(parsed['geodata-mode'], isFalse);
      expect(parsed['profile']['store-selected'], isTrue);
      expect(parsed['tun']['enable'], isTrue);
      expect(parsed['tun']['stack'], 'gvisor');
      expect(parsed['tun']['mtu'], 9000);
      expect(parsed['tun']['inet4-address'], ['198.18.0.1/30']);
      expect((parsed['tun'] as YamlMap).containsKey('inet6-address'), isFalse);
      expect(parsed['tun']['file-descriptor'], 42);
      expect(parsed['tun']['auto-route'], isFalse);
      expect(parsed['dns']['enable'], isTrue);
      expect(parsed['dns']['cache-algorithm'], 'arc');
      expect(parsed['dns']['enhanced-mode'], 'fake-ip');
      expect(
        parsed['dns']['proxy-server-nameserver'],
        ['223.5.5.5', '119.29.29.29'],
      );
      expect((parsed['dns'] as YamlMap).containsKey('fallback'), isFalse);

      final rules = parsed['rules'] as YamlList;
      expect(rules.first, 'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve');
      expect(rules, contains('IP-CIDR,192.168.0.0/16,DIRECT,no-resolve'));
      expect(rules, contains('DOMAIN-SUFFIX,cn,DIRECT'));
      expect(rules, contains('GEOIP,CN,DIRECT'));
      expect(
        rules.indexOf('GEOIP,CN,DIRECT'),
        lessThan(rules.indexOf('MATCH,Proxy')),
      );
    });

    test('skips duplicate Mainland China bypass rules when disabled or already present', () {
      final withoutBypass = generator.generateRuntimeYaml(
        _sampleSubscription,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:24567',
          controllerSecret: 'sec',
          settings: AppSettings(bypassLan: false),
        ),
      );
      final parsedNoBypass = loadYaml(withoutBypass) as YamlMap;
      final rulesNoBypass = parsedNoBypass['rules'] as YamlList;
      expect(rulesNoBypass, isNot(contains('GEOIP,CN,DIRECT')));

      const withExistingCn = '''
proxies:
  - name: "HK-01"
    type: ss
    server: example.com
    port: 443
    cipher: aes-128-gcm
    password: pass
rules:
  - GEOIP,CN,DIRECT
  - MATCH,DIRECT
''';
      final preserved = generator.generateRuntimeYaml(
        withExistingCn,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:24567',
          controllerSecret: 'sec',
          settings: AppSettings(bypassLan: true),
        ),
      );
      final parsedPreserved = loadYaml(preserved) as YamlMap;
      final rulesPreserved = parsedPreserved['rules'] as YamlList;
      expect(
        rulesPreserved.where((r) => r.toString() == 'GEOIP,CN,DIRECT').length,
        1,
      );
      expect(rulesPreserved, isNot(contains('DOMAIN-SUFFIX,qq.com,DIRECT')));
    });

    test('applies advanced overrides (IPv6, Sniffer, redir-host DNS, custom port)', () {
      final runtimeYaml = generator.generateRuntimeYaml(
        _sampleSubscription,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:24567',
          controllerSecret: 'sec',
          settings: AppSettings(
            ipv6Enabled: true,
            snifferEnabled: true,
            unifiedDelay: false,
            dnsEnhancedMode: DnsEnhancedMode.redirHost,
            mixedPort: 10809,
          ),
        ),
      );
      final parsed = loadYaml(runtimeYaml) as YamlMap;
      expect(runtimeYaml, isNot(contains(r'\/')));
      expect(parsed['ipv6'], isTrue);
      expect(parsed['unified-delay'], isFalse);
      expect(parsed['mixed-port'], 10809);
      expect(parsed['geodata-loader'], 'standard');
      expect(parsed['tun']['inet6-address'], ['fdfe:dcba:9876::1/126']);
      expect(parsed['sniffer']['enable'], isTrue);
      expect(parsed['dns']['enhanced-mode'], 'redir-host');
      expect(parsed['dns']['ipv6'], isTrue);
      expect(parsed['dns']['respect-rules'], isTrue);
      expect(parsed['dns']['fallback'], isNotEmpty);

      final rules = parsed['rules'] as YamlList;
      expect(rules, contains('GEOSITE,cn,DIRECT'));
      expect(rules, contains('AND,((GEOSITE,samsung),(GEOIP,CN)),DIRECT'));
      expect(rules, contains('GEOSITE,geolocation-!cn,Proxy'));
      expect(
        rules.indexOf('GEOSITE,cn,DIRECT'),
        lessThan(rules.indexOf('AND,((GEOSITE,samsung),(GEOIP,CN)),DIRECT')),
      );
      expect(
        rules.indexOf('AND,((GEOSITE,samsung),(GEOIP,CN)),DIRECT'),
        lessThan(rules.indexOf('GEOSITE,geolocation-!cn,Proxy')),
      );
      expect(
        rules.indexOf('GEOSITE,geolocation-!cn,Proxy'),
        lessThan(rules.indexOf('GEOIP,CN,DIRECT')),
      );
    });

    test('injects respect-rules and proxy-server-nameserver when subscription DNS uses fallback', () {
      const yamlWithFallbackDns = '''
dns:
  enable: true
  nameserver:
    - 223.5.5.5
  fallback:
    - https://1.1.1.1/dns-query
proxies:
  - name: "HK-01"
    type: ss
    server: example.com
    port: 443
    cipher: aes-128-gcm
    password: pass
rules:
  - MATCH,DIRECT
''';
      final runtimeYaml = generator.generateRuntimeYaml(
        yamlWithFallbackDns,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:24567',
          controllerSecret: 'sec',
          settings: AppSettings(),
        ),
      );
      final parsed = loadYaml(runtimeYaml) as YamlMap;
      final dns = parsed['dns'] as YamlMap;
      expect(dns['respect-rules'], isTrue);
      expect(dns['cache-algorithm'], 'arc');
      expect(dns['proxy-server-nameserver'], ['223.5.5.5', '119.29.29.29']);
    });

    test('parses proxies and proxy-groups preview including include-all & filter', () {
      const yamlWithIncludeAll = '''
proxies:
  - name: "🇭🇰 HK-01"
    type: hysteria2
    server: hk.example.com
    port: 443
  - name: "🇺🇸 US-01"
    type: vless
    server: us.example.com
    port: 443
proxy-groups:
  - name: "节点选择"
    type: select
    include-all-proxies: true
  - name: "美国专线"
    type: url-test
    include-all: true
    filter: "US"
''';
      final preview = generator.parseProxiesPreview(yamlWithIncludeAll);
      expect(preview.groupOrder, ['节点选择', '美国专线']);
      expect(preview.leafOrder, ['🇭🇰 HK-01', '🇺🇸 US-01']);
      expect(preview.proxies['节点选择']!.all, ['🇭🇰 HK-01', '🇺🇸 US-01']);
      expect(preview.proxies['美国专线']!.all, ['🇺🇸 US-01']);
      expect(preview.proxies['🇭🇰 HK-01']!.shortProtocolTag, 'HY2');
      expect(preview.proxies['🇭🇰 HK-01']!.server, 'hk.example.com');
      expect(preview.proxies['🇭🇰 HK-01']!.port, 443);
      expect(preview.proxies['🇺🇸 US-01']!.server, 'us.example.com');
      expect(preview.proxies['🇺🇸 US-01']!.port, 443);
    });

    test('strips legacy listener ports and dns.listen while normalizing fake-ip-range', () {
      const legacyYaml = '''
port: 7890
socks-port: 7891
dns:
  enable: true
  listen: 0.0.0.0:53
  fake-ip-range: 198.19.0.1/16
  nameserver:
    - 223.5.5.5
proxies:
  - name: "HK-01"
    type: ss
    server: example.com
    port: 443
    cipher: aes-128-gcm
    password: pass
rules:
  - MATCH,DIRECT
''';
      final runtimeYaml = generator.generateRuntimeYaml(
        legacyYaml,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:24567',
          controllerSecret: 'sec',
          settings: AppSettings(),
        ),
      );
      final parsed = loadYaml(runtimeYaml) as YamlMap;
      expect(parsed.containsKey('port'), isFalse);
      expect(parsed.containsKey('socks-port'), isFalse);
      final dns = parsed['dns'] as YamlMap;
      expect(dns.containsKey('listen'), isFalse);
      expect(dns['fake-ip-range'], '198.18.0.1/16');
    });

    test('pickAvailablePortOrPreferred falls back when preferred port is busy', () async {
      final occupied = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(occupied.close);

      final picked =
          await ConfigGenerator.pickAvailablePortOrPreferred(occupied.port);
      expect(picked, isNot(equals(occupied.port)));
      expect(picked, inInclusiveRange(1024, 65535));
    });

    test('parseProxiesPreviewAsync and generateRuntimeYamlAsync handle large YAML via isolate', () async {
      final buf = StringBuffer()..writeln('proxies:');
      final names = <String>[];
      for (var i = 0; i < 200; i++) {
        final name = 'Node-$i-LargeProfile';
        names.add(name);
        buf.writeln('  - name: "$name"');
        buf.writeln('    type: vless');
        buf.writeln('    server: s$i.example.com');
        buf.writeln('    port: 443');
        buf.writeln('    uuid: 11111111-1111-1111-1111-111111111111');
      }
      buf.writeln('proxy-groups:');
      buf.writeln('  - name: "Proxy"');
      buf.writeln('    type: select');
      buf.writeln('    proxies:');
      for (final name in names) {
        buf.writeln('      - "$name"');
      }
      buf.writeln('rules:');
      buf.writeln('  - MATCH,Proxy');

      final largeYaml = buf.toString();
      expect(largeYaml.length, greaterThan(16384));

      final preview =
          await generator.parseProxiesPreviewAsync(largeYaml, isEn: true);
      expect(preview.leafOrder.length, 200);
      expect(preview.groupOrder, ['Proxy']);

      final runtimeYaml = await generator.generateRuntimeYamlAsync(
        largeYaml,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:24567',
          controllerSecret: 'sec',
          settings: AppSettings(),
        ),
        isEn: true,
      );
      expect(runtimeYaml, isNot(contains(r'\/')));
      expect(generator.validateRawYaml(runtimeYaml).isValid, isTrue);
    });
  });
}
