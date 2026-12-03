import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/config/config_generator.dart';
import 'package:pomelo/core/config/share_link_converter.dart';
import 'package:pomelo/core/models/settings_models.dart';
import 'package:yaml/yaml.dart';

void main() {
  const converter = ShareLinkConverter();
  const generator = ConfigGenerator();

  group('ShareLinkConverter', () {
    test('converts Base64 multi-protocol subscription to valid Clash YAML', () {
      final vmessPayload = base64Encode(
        utf8.encode(
          jsonEncode({
            'v': '2',
            'ps': '🇯🇵 Tokyo VMess',
            'add': 'jp.example.com',
            'port': '443',
            'id': '11111111-1111-1111-1111-111111111111',
            'aid': '0',
            'net': 'ws',
            'tls': 'tls',
            'host': 'cdn.example.com',
            'path': '/ws',
          }),
        ),
      );
      final ssUserInfo = base64Encode(utf8.encode('aes-128-gcm:pass123'));
      final rawLines = [
        'ss://$ssUserInfo@hk.example.com:8388#HK-SS',
        'vmess://$vmessPayload',
        'vless://22222222-2222-2222-2222-222222222222@us.example.com:443?security=reality&pbk=pubKey123&sid=abcd&sni=www.microsoft.com&fp=chrome#US-Reality',
        'trojan://secretpass@sg.example.com:443?sni=sg.example.com#SG-Trojan',
        'hy2://hy2pass@eu.example.com:443?sni=eu.example.com&insecure=1#EU-HY2',
      ].join('\n');

      final b64Subscription = base64Encode(utf8.encode(rawLines));
      expect(ShareLinkConverter.looksLikeShareLinks(b64Subscription), isTrue);

      final yamlStr = converter.tryConvertToClashYaml(b64Subscription);

      expect(yamlStr, isNotNull);
      final validation = generator.validateRawYaml(yamlStr!);
      expect(validation.isValid, isTrue);
      expect(validation.nodeCount, 5);

      final parsed = loadYaml(yamlStr) as YamlMap;
      final proxies = parsed['proxies'] as YamlList;
      expect(proxies[0]['type'], 'ss');
      expect(proxies[1]['type'], 'vmess');
      expect(proxies[2]['type'], 'vless');
      expect(proxies[2]['reality-opts']['public-key'], 'pubKey123');
      expect(proxies[3]['type'], 'trojan');
      expect(proxies[4]['type'], 'hysteria2');
    });

    test('parses VLESS Reality (default fp/xudp), WS (early-data + stray % fragment), XHTTP, HTTPUpgrade, and gRPC', () {
      const links = '''
\uFEFFVLESS://11111111-1111-1111-1111-111111111111@reality.example.com:443?security=reality&pbk=PubKeyXYZ&sni=www.apple.com&flow=XTLS-RPRX-VISION#🇺🇸 Reality NoFP
vless://22222222-2222-2222-2222-222222222222@ws.example.com:443?type=ws&security=tls&sni=cdn.ws.example.com&host=cdn.ws.example.com&path=%2Fws%3Fed%3D2048&alpn=h2,http/1.1&allowInsecure=true#🇭🇰 HK 100% Free
vless://33333333-3333-3333-3333-333333333333@xhttp.example.com:443?type=xhttp&mode=auto&host=x.example.com&path=%2Fxhttp&security=reality&pbk=PubKeyX&sid=01ab#🇸🇬 XHTTP
vless://44444444-4444-4444-4444-444444444444@up.example.com:443?type=httpupgrade&security=tls&path=%2Fup&ed=2560&host=up.example.com#🇯🇵 HTTPUpgrade
vless://55555555-5555-5555-5555-555555555555@grpc.example.com:443?type=grpc&security=tls&serviceName=my.grpc.Svc#🇹🇼 gRPC
''';

      expect(ShareLinkConverter.looksLikeShareLinks(links), isTrue);
      final yamlStr = converter.tryConvertToClashYaml(links, isEn: true);
      expect(yamlStr, isNotNull);

      final parsed = loadYaml(yamlStr!) as YamlMap;
      final proxies = parsed['proxies'] as YamlList;
      expect(proxies.length, 5);

      // 1. VLESS Reality without fp -> defaults to chrome, xudp true, lowercases flow
      final reality = proxies[0] as YamlMap;
      expect(reality['client-fingerprint'], 'chrome');
      expect(reality['xudp'], isTrue);
      expect(reality['flow'], 'xtls-rprx-vision');
      expect(reality['tls'], isTrue);
      expect(reality['reality-opts']['public-key'], 'PubKeyXYZ');
      expect(reality['reality-opts']['short-id'], '');

      // 2. VLESS WS with ?ed=2048 embedded in path, alpn list, allowInsecure=true, stray % in fragment
      final ws = proxies[1] as YamlMap;
      expect(ws['name'], '🇭🇰 HK 100% Free');
      expect(ws['network'], 'ws');
      expect(ws['alpn'], ['h2', 'http/1.1']);
      expect(ws['skip-cert-verify'], isTrue);
      expect(ws['ws-opts']['path'], '/ws');
      expect(ws['ws-opts']['max-early-data'], 2048);
      expect(ws['ws-opts']['early-data-header-name'], 'Sec-WebSocket-Protocol');

      // 3. VLESS XHTTP
      final xhttp = proxies[2] as YamlMap;
      expect(xhttp['network'], 'xhttp');
      expect(xhttp['xhttp-opts']['mode'], 'auto');
      expect(xhttp['xhttp-opts']['path'], '/xhttp');
      expect(xhttp['xhttp-opts']['host'], 'x.example.com');

      // 4. VLESS HTTPUpgrade
      final up = proxies[3] as YamlMap;
      expect(up['network'], 'ws');
      expect(up['ws-opts']['v2ray-http-upgrade'], isTrue);
      expect(up['ws-opts']['v2ray-http-upgrade-fast-open'], isTrue);

      // 5. VLESS gRPC
      final grpc = proxies[4] as YamlMap;
      expect(grpc['network'], 'grpc');
      expect(grpc['grpc-opts']['grpc-service-name'], 'my.grpc.Svc');

      // Ensure runtime YAML generation succeeds cleanly
      final runtimeYaml = generator.generateRuntimeYaml(
        yamlStr,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:19090',
          controllerSecret: 'sec',
          settings: AppSettings(),
        ),
        isEn: true,
      );
      expect(generator.validateRawYaml(runtimeYaml).isValid, isTrue);
    });

    test('parses Shadowrocket Base64-authority VLESS Reality+Vision and WS formats', () {
      final srRealityAuth = base64Encode(
        utf8.encode('auto:11111111-1111-1111-1111-111111111111@198.51.100.10:443'),
      );
      final srWsAuth = base64Encode(
        utf8.encode('none:22222222-2222-2222-2222-222222222222@198.51.100.11:443'),
      );
      final links = [
        'vless://$srRealityAuth?remarks=demo2026&tls=1&peer=www.bing.com&udp=1&xtls=2&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=0123456789ab',
        'vless://$srWsAuth?remarks=SR-WS&tls=1&obfs=websocket&obfsParam=cdn.example.com&path=/ws',
      ].join('\n');

      expect(ShareLinkConverter.looksLikeShareLinks(links), isTrue);
      final yamlStr = converter.tryConvertToClashYaml(links, isEn: true);
      expect(yamlStr, isNotNull);

      final parsed = loadYaml(yamlStr!) as YamlMap;
      final proxies = parsed['proxies'] as YamlList;
      expect(proxies.length, 2);

      final r = proxies[0] as YamlMap;
      expect(r['name'], 'demo2026');
      expect(r['type'], 'vless');
      expect(r['server'], '198.51.100.10');
      expect(r['port'], 443);
      expect(r['uuid'], '11111111-1111-1111-1111-111111111111');
      expect(r['tls'], isTrue);
      expect(r['client-fingerprint'], 'chrome');
      expect(r['servername'], 'www.bing.com');
      expect(r['flow'], 'xtls-rprx-vision');
      expect(r['udp'], isTrue);
      expect(r['network'], 'tcp');
      expect(
        r['reality-opts']['public-key'],
        'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
      );
      expect(r['reality-opts']['short-id'], '0123456789ab');

      final ws = proxies[1] as YamlMap;
      expect(ws['name'], 'SR-WS');
      expect(ws['uuid'], '22222222-2222-2222-2222-222222222222');
      expect(ws['network'], 'ws');
      expect(ws['ws-opts']['path'], '/ws');
      expect(ws['ws-opts']['headers']['Host'], 'cdn.example.com');

      final runtimeYaml = generator.generateRuntimeYaml(
        yamlStr,
        const RuntimeConfigOptions(
          controllerAddress: '127.0.0.1:19090',
          controllerSecret: 'sec',
          settings: AppSettings(),
        ),
        isEn: true,
      );
      expect(generator.validateRawYaml(runtimeYaml).isValid, isTrue);
    });

    test('parses tuic:// and wireguard:// / wg:// share links', () {
      final links = [
        'tuic://11111111-1111-1111-1111-111111111111:tuic-pass@tuic.example.com:8443?sni=tuic.example.com&alpn=h3&congestion_control=bbr&udp_relay_mode=native&reduce_rtt=1#TUIC-JP',
        'wireguard://AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA%3D@wg.example.com:51820?publickey=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB%3D&address=172.16.0.2/32,fd00::2/128&mtu=1420&reserved=1,2,3#WG-US',
        'wg://CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC%3D@wg2.example.com:51820?public-key=DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD%3D&ip=10.0.0.2#WG-SG',
      ].join('\n');

      expect(ShareLinkConverter.looksLikeShareLinks(links), isTrue);
      final yamlStr = converter.tryConvertToClashYaml(links, isEn: true);
      expect(yamlStr, isNotNull);

      final parsed = loadYaml(yamlStr!) as YamlMap;
      final proxies = parsed['proxies'] as YamlList;
      expect(proxies.length, 3);

      final tuic = proxies[0] as YamlMap;
      expect(tuic['name'], 'TUIC-JP');
      expect(tuic['type'], 'tuic');
      expect(tuic['uuid'], '11111111-1111-1111-1111-111111111111');
      expect(tuic['password'], 'tuic-pass');
      expect(tuic['congestion-controller'], 'bbr');
      expect(tuic['udp-relay-mode'], 'native');
      expect(tuic['reduce-rtt'], isTrue);
      expect(tuic['alpn'], ['h3']);

      final wg = proxies[1] as YamlMap;
      expect(wg['name'], 'WG-US');
      expect(wg['type'], 'wireguard');
      expect(wg['server'], 'wg.example.com');
      expect(wg['port'], 51820);
      expect(wg['ip'], '172.16.0.2/32');
      expect(wg['ipv6'], 'fd00::2/128');
      expect(wg['mtu'], 1420);
      expect(wg['reserved'], [1, 2, 3]);

      final wg2 = proxies[2] as YamlMap;
      expect(wg2['name'], 'WG-SG');
      expect(wg2['ip'], '10.0.0.2');

      expect(generator.validateRawYaml(yamlStr).isValid, isTrue);
    });

    test('returns null for unrecognized text', () {
      expect(converter.tryConvertToClashYaml('just plain text'), isNull);
    });
  });
}
