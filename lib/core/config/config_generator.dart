import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import '../models/proxy_models.dart';
import '../models/settings_models.dart';

ParsedProxiesPreview _parseProxiesPreviewEntry(
  ({String rawYaml, bool isEn}) args,
) =>
    const ConfigGenerator().parseProxiesPreview(args.rawYaml, isEn: args.isEn);

String _generateRuntimeYamlEntry(
  ({String rawYaml, RuntimeConfigOptions options, bool isEn}) args,
) =>
    const ConfigGenerator()
        .generateRuntimeYaml(args.rawYaml, args.options, isEn: args.isEn);

class ParsedProxiesPreview {
  const ParsedProxiesPreview({
    required this.proxies,
    required this.groupOrder,
    this.leafOrder = const [],
  });

  final Map<String, ProxyNode> proxies;
  final List<String> groupOrder;
  final List<String> leafOrder;
}

class ConfigValidationResult {
  const ConfigValidationResult({
    required this.isValid,
    this.nodeCount = 0,
    this.groupCount = 0,
    this.error,
  });

  final bool isValid;
  final int nodeCount;
  final int groupCount;
  final String? error;
}

class RuntimeConfigOptions {
  const RuntimeConfigOptions({
    required this.controllerAddress,
    required this.controllerSecret,
    required this.settings,
    this.tunFileDescriptor,
    this.lowMemoryMode = false,
    this.desktopTunMode = false,
  });

  final String controllerAddress;
  final String controllerSecret;
  final AppSettings settings;

  /// Passed on Android/iOS when the OS VpnService / NEPacketTunnelProvider owns the TUN fd.
  final int? tunFileDescriptor;

  /// Enables conservative memory settings (recommended on iOS NetworkExtension's 50MB limit).
  final bool lowMemoryMode;

  /// Uses native Windows Wintun TUN routing (`auto-route`, `mixed` stack) instead of mobile fd TUN.
  final bool desktopTunMode;
}

/// Parses, validates, and safely overrides Clash/mihomo YAML subscriptions
/// to produce a hardened `runtime.yaml` ready for mobile execution.
class ConfigGenerator {
  const ConfigGenerator();

  static const int _isolateThresholdBytes = 16384;

  static const _secretChars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  static const List<String> _mainlandDirectRules = [
    'DOMAIN-SUFFIX,cn,DIRECT',
    'DOMAIN-SUFFIX,qq.com,DIRECT',
    'DOMAIN-SUFFIX,wechat.com,DIRECT',
    'DOMAIN-SUFFIX,weixin.qq.com,DIRECT',
    'DOMAIN-SUFFIX,tenpay.com,DIRECT',
    'DOMAIN-SUFFIX,gtimg.com,DIRECT',
    'DOMAIN-SUFFIX,qpic.cn,DIRECT',
    'DOMAIN-SUFFIX,alipay.com,DIRECT',
    'DOMAIN-SUFFIX,alipayobjects.com,DIRECT',
    'DOMAIN-SUFFIX,alicdn.com,DIRECT',
    'DOMAIN-SUFFIX,aliyun.com,DIRECT',
    'DOMAIN-SUFFIX,taobao.com,DIRECT',
    'DOMAIN-SUFFIX,tmall.com,DIRECT',
    'DOMAIN-SUFFIX,jd.com,DIRECT',
    'DOMAIN-SUFFIX,360buyimg.com,DIRECT',
    'DOMAIN-SUFFIX,baidu.com,DIRECT',
    'DOMAIN-SUFFIX,bdstatic.com,DIRECT',
    'DOMAIN-SUFFIX,bilibili.com,DIRECT',
    'DOMAIN-SUFFIX,hdslb.com,DIRECT',
    'DOMAIN-SUFFIX,bilivideo.com,DIRECT',
    'DOMAIN-SUFFIX,douyin.com,DIRECT',
    'DOMAIN-SUFFIX,douyinpic.com,DIRECT',
    'DOMAIN-SUFFIX,douyinvod.com,DIRECT',
    'DOMAIN-SUFFIX,bytedance.com,DIRECT',
    'DOMAIN-SUFFIX,byteimg.com,DIRECT',
    'DOMAIN-SUFFIX,toutiao.com,DIRECT',
    'DOMAIN-SUFFIX,snssdk.com,DIRECT',
    'DOMAIN-SUFFIX,xiaohongshu.com,DIRECT',
    'DOMAIN-SUFFIX,xhscdn.com,DIRECT',
    'DOMAIN-SUFFIX,weibo.com,DIRECT',
    'DOMAIN-SUFFIX,zhihu.com,DIRECT',
    'DOMAIN-SUFFIX,meituan.com,DIRECT',
    'DOMAIN-SUFFIX,dianping.com,DIRECT',
    'DOMAIN-SUFFIX,pinduoduo.com,DIRECT',
    'DOMAIN-SUFFIX,yangkeduo.com,DIRECT',
    'DOMAIN-SUFFIX,163.com,DIRECT',
    'DOMAIN-SUFFIX,126.net,DIRECT',
    'DOMAIN-SUFFIX,netease.com,DIRECT',
    'DOMAIN-SUFFIX,xiaomi.com,DIRECT',
    'DOMAIN-SUFFIX,mi.com,DIRECT',
    'DOMAIN-SUFFIX,miui.com,DIRECT',
    'DOMAIN-SUFFIX,huawei.com,DIRECT',
    'DOMAIN-SUFFIX,dbankcdn.com,DIRECT',
    'DOMAIN-SUFFIX,didiglobal.com,DIRECT',
    'DOMAIN-SUFFIX,amap.com,DIRECT',
    'DOMAIN-SUFFIX,iqiyi.com,DIRECT',
    'DOMAIN-SUFFIX,youku.com,DIRECT',
    'DOMAIN-SUFFIX,kuaishou.com,DIRECT',
    'DOMAIN-SUFFIX,kwaicdn.com,DIRECT',
    'DOMAIN-SUFFIX,ctrip.com,DIRECT',
    'DOMAIN-SUFFIX,cmbchina.com,DIRECT',
    'DOMAIN-SUFFIX,ccb.com,DIRECT',
    'DOMAIN-SUFFIX,abchina.com,DIRECT',
    'GEOIP,CN,DIRECT',
  ];

  static String generateSecret({int length = 32}) {
    final rng = Random.secure();
    return List.generate(
      length,
      (_) => _secretChars[rng.nextInt(_secretChars.length)],
    ).join();
  }

  /// Picks an available localhost TCP port for external-controller.
  static Future<int> pickAvailablePort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  /// Checks whether [preferredPort] can be bound on loopback; falls back to a random free port if busy.
  static Future<int> pickAvailablePortOrPreferred(int preferredPort) async {
    if (preferredPort >= 1024 && preferredPort <= 65535) {
      try {
        final socket =
            await ServerSocket.bind(InternetAddress.loopbackIPv4, preferredPort);
        await socket.close();
        return preferredPort;
      } on SocketException {
        // Preferred port is already in use (e.g., another proxy app on 7890)
      }
    }
    return pickAvailablePort();
  }

  /// Validates that raw YAML is a well-formed mapping containing proxies or proxy-providers.
  ConfigValidationResult validateRawYaml(String rawYaml, {bool isEn = false}) {
    if (rawYaml.trim().isEmpty) {
      return ConfigValidationResult(
        isValid: false,
        error: isEn ? 'Profile content is empty' : '配置文件内容为空',
      );
    }

    try {
      final doc = loadYaml(rawYaml);
      if (doc is! YamlMap) {
        return ConfigValidationResult(
          isValid: false,
          error: isEn
              ? 'Root node must be a YAML mapping (invalid Clash config)'
              : '配置根节点必须是 YAML 映射（非 Clash 配置格式）',
        );
      }

      final proxies = doc['proxies'];
      final providers = doc['proxy-providers'];
      final groups = doc['proxy-groups'];

      final nodeCount = proxies is YamlList ? proxies.length : 0;
      final providerCount = providers is YamlMap ? providers.length : 0;
      final groupCount = groups is YamlList ? groups.length : 0;

      if (nodeCount == 0 && providerCount == 0) {
        return ConfigValidationResult(
          isValid: false,
          error: isEn
              ? 'No valid proxies or proxy-providers found in config'
              : '未在配置中找到有效代理节点（proxies 或 proxy-providers）',
        );
      }

      return ConfigValidationResult(
        isValid: true,
        nodeCount: nodeCount,
        groupCount: groupCount,
      );
    } catch (e) {
      return ConfigValidationResult(
        isValid: false,
        error: isEn ? 'YAML parse failed: $e' : 'YAML 语法解析失败：$e',
      );
    }
  }

  /// Parses `proxies` and `proxy-groups` directly from a Clash/mihomo YAML
  /// so the Proxies page immediately reflects the active subscription's real
  /// nodes even before the VPN core is started.
  ParsedProxiesPreview parseProxiesPreview(String rawYaml, {bool isEn = false}) {
    final doc = loadYaml(rawYaml);
    if (doc is! YamlMap) {
      return const ParsedProxiesPreview(proxies: {}, groupOrder: []);
    }

    final proxiesMap = <String, ProxyNode>{
      'DIRECT': const ProxyNode(name: 'DIRECT', type: 'Direct'),
      'REJECT': const ProxyNode(name: 'REJECT', type: 'Reject'),
    };
    final leafOrder = <String>[];

    final rawProxies = doc['proxies'];
    if (rawProxies is YamlList) {
      for (final item in rawProxies) {
        if (item is! YamlMap) continue;
        final name = item['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        final type = item['type']?.toString().trim() ?? 'Unknown';
        final udp = item['udp'] == true;
        final rawServer = item['server']?.toString().trim();
        final server =
            (rawServer != null && rawServer.isNotEmpty) ? rawServer : null;
        final rawPort = item['port'];
        final port = rawPort is int
            ? rawPort
            : int.tryParse(rawPort?.toString().trim() ?? '');
        proxiesMap[name] = ProxyNode(
          name: name,
          type: type,
          udp: udp,
          server: server,
          port: port,
        );
        leafOrder.add(name);
      }
    }

    final groupOrder = <String>[];
    final rawGroups = doc['proxy-groups'];
    if (rawGroups is YamlList && rawGroups.isNotEmpty) {
      for (final item in rawGroups) {
        if (item is! YamlMap) continue;
        final name = item['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;

        final rawType = (item['type']?.toString() ?? 'select').toLowerCase();
        final normalizedType = switch (rawType) {
          'select' => 'Selector',
          'url-test' => 'URLTest',
          'fallback' => 'Fallback',
          'load-balance' => 'LoadBalance',
          'relay' => 'Relay',
          _ => rawType,
        };

        final hidden = item['hidden'] == true;
        final members = <String>[];
        final rawMembers = item['proxies'];
        if (rawMembers is YamlList) {
          for (final m in rawMembers) {
            final memberName = m.toString();
            if (!members.contains(memberName)) {
              members.add(memberName);
            }
          }
        }

        // If group pulls nodes from remote proxy-providers (`use:`), show a hint until core connects
        final rawUse = item['use'];
        if (rawUse is YamlList && rawUse.isNotEmpty && members.isEmpty && leafOrder.isEmpty) {
          for (final provider in rawUse) {
            final label = isEn
                ? 'Provider: $provider (loads on connect)'
                : 'Provider: $provider (连接后加载)';
            members.add(label);
            proxiesMap[label] = ProxyNode(name: label, type: 'Provider');
          }
        }

        // Support mihomo `include-all` / `include-all-proxies` + `filter` / `exclude-filter`
        final includeAll =
            item['include-all'] == true || item['include-all-proxies'] == true;
        if (includeAll) {
          final filterStr = item['filter']?.toString();
          final excludeStr = item['exclude-filter']?.toString();
          RegExp? filterRe;
          RegExp? excludeRe;
          try {
            if (filterStr != null && filterStr.isNotEmpty) {
              filterRe = RegExp(filterStr);
            }
            if (excludeStr != null && excludeStr.isNotEmpty) {
              excludeRe = RegExp(excludeStr);
            }
          } catch (_) {
            // Ignore unsupported PCRE flags in Dart RegExp
          }

          for (final leaf in leafOrder) {
            if (filterRe != null && !filterRe.hasMatch(leaf)) continue;
            if (excludeRe != null && excludeRe.hasMatch(leaf)) continue;
            if (!members.contains(leaf)) {
              members.add(leaf);
            }
          }
        }

        proxiesMap[name] = ProxyNode(
          name: name,
          type: normalizedType,
          now: members.isNotEmpty ? members.first : null,
          all: members,
          hidden: hidden,
          icon: item['icon']?.toString(),
        );

        if (!hidden && name.toUpperCase() != 'GLOBAL') {
          groupOrder.add(name);
        }
      }
    }

    // Fallback: if subscription has proxies but no proxy-groups, create a default group
    if (groupOrder.isEmpty && leafOrder.isNotEmpty) {
      final defaultGroup = isEn ? 'Proxy' : '节点选择';
      proxiesMap[defaultGroup] = ProxyNode(
        name: defaultGroup,
        type: 'Selector',
        now: leafOrder.first,
        all: leafOrder,
      );
      groupOrder.add(defaultGroup);
    }

    return ParsedProxiesPreview(
      proxies: proxiesMap,
      groupOrder: groupOrder,
      leafOrder: leafOrder,
    );
  }

  /// Generates a hardened runtime YAML by overriding controller, security,
  /// TUN, DNS, profile persistence, and memory settings on top of the raw subscription.
  String generateRuntimeYaml(
    String rawYaml,
    RuntimeConfigOptions options, {
    bool isEn = false,
  }) {
    final validation = validateRawYaml(rawYaml, isEn: isEn);
    if (!validation.isValid) {
      throw FormatException(
        validation.error ?? (isEn ? 'Invalid configuration file' : '无效的配置文件'),
      );
    }

    final parsed = loadYaml(rawYaml) as YamlMap;
    final editor = YamlEditor(rawYaml);

    // 1. Hardened loopback-only API controller & random secret
    editor.update(['external-controller'], options.controllerAddress);
    editor.update(['secret'], options.controllerSecret);
    editor.update(['allow-lan'], false);
    editor.update(['mode'], options.settings.mode.apiValue);
    editor.update(['log-level'], 'info');
    editor.update(['ipv6'], options.settings.ipv6Enabled);
    editor.update(['unified-delay'], options.settings.unifiedDelay);
    editor.update(['mixed-port'], options.settings.mixedPort);
    editor.update(['tcp-concurrent'], true);
    editor.update(['find-process-mode'], 'off');

    // Remove insecure or conflicting desktop controller/listener fields if present
    for (final key in [
      'external-ui',
      'external-controller-tls',
      'external-controller-unix',
      'port',
      'socks-port',
      'redir-port',
      'tproxy-port',
    ]) {
      if (parsed.containsKey(key)) {
        editor.remove([key]);
      }
    }

    // 2. Persist user selector choices & fake-ip cache
    editor.update(['profile'], {
      'store-selected': true,
      'store-fake-ip': true,
    });

    // 3. Geo data memory & auto-update policy
    editor.update(
      ['geodata-loader'],
      options.lowMemoryMode ? 'memconservative' : 'standard',
    );
    editor.update(['geo-auto-update'], options.settings.geoAutoUpdate);
    editor.update(['geo-update-interval'], 24);
    if (options.lowMemoryMode) {
      editor.update(['geodata-mode'], false);
    }

    // 4. TUN configuration (desktop Wintun auto-route vs. mobile VpnService / PacketTunnel fd)
    final Map<String, dynamic> tunConfig;
    if (options.desktopTunMode) {
      tunConfig = options.settings.tunEnabled
          ? <String, dynamic>{
              'enable': true,
              'stack': 'mixed',
              'mtu': 1500,
              'inet4-address': ['198.18.0.1/30'],
              if (options.settings.ipv6Enabled)
                'inet6-address': ['fdfe:dcba:9876::1/126'],
              'dns-hijack': ['any:53', 'tcp://any:53'],
              'auto-route': true,
              'auto-detect-interface': true,
              'strict-route': true,
            }
          : <String, dynamic>{'enable': false};
    } else {
      // Mobile TUN: routing is managed by Android VpnService / iOS PacketTunnel.
      // Uses gvisor user-space stack (required for non-root Android VpnService fd)
      // and 198.18.0.1/30 to align with mihomo's parseTun() derived from fake-ip-range 198.18.0.1/16.
      tunConfig = <String, dynamic>{
        'enable': options.settings.tunEnabled,
        'stack': 'gvisor',
        'mtu': 9000,
        'inet4-address': ['198.18.0.1/30'],
        if (options.settings.ipv6Enabled)
          'inet6-address': ['fdfe:dcba:9876::1/126'],
        'dns-hijack': ['any:53', 'tcp://any:53'],
        'auto-route': false,
        'auto-detect-interface': false,
        'strict-route': false,
        if (options.tunFileDescriptor != null)
          'file-descriptor': options.tunFileDescriptor,
      };
    }
    editor.update(['tun'], tunConfig);

    // 4.5 Domain Sniffer override
    editor.update(['sniffer'], {
      'enable': options.settings.snifferEnabled,
      'parse-pure-ip': true,
      'sniff': {
        'HTTP': {
          'ports': [80, '8080-8880'],
          'override-destination': true,
        },
        'TLS': {
          'ports': [443, 8443],
        },
        'QUIC': {
          'ports': [443, 8443],
        },
      },
    });

    // 5. Ensure DNS is enabled and avoids direct blocked-DoH timeouts
    final existingDns = parsed['dns'];
    if (existingDns is! YamlMap || existingDns['enable'] != true) {
      final isRedirHost =
          options.settings.dnsEnhancedMode == DnsEnhancedMode.redirHost;
      editor.update(['dns'], {
        'enable': true,
        'cache-algorithm': 'arc',
        'ipv6': options.settings.ipv6Enabled,
        'enhanced-mode': options.settings.dnsEnhancedMode.apiValue,
        'fake-ip-range': '198.18.0.1/16',
        'fake-ip-filter': [
          '*.lan',
          '*.local',
          'localhost.ptlogin2.qq.com',
          '+.msftconnecttest.com',
          '+.msftncsi.com',
          'time.*.com',
          'ntp.*.com',
          '+.pool.ntp.org',
        ],
        'default-nameserver': [
          '223.5.5.5',
          '119.29.29.29',
        ],
        'proxy-server-nameserver': [
          '223.5.5.5',
          '119.29.29.29',
        ],
        'nameserver': [
          '223.5.5.5',
          '119.29.29.29',
        ],
        if (isRedirHost) ...{
          'respect-rules': true,
          'fallback': [
            'https://1.1.1.1/dns-query',
            'https://8.8.8.8/dns-query',
          ],
          'fallback-filter': {
            'geoip': true,
            'geoip-code': 'CN',
            'ipcidr': ['240.0.0.0/4', '0.0.0.0/32'],
          },
        },
      });
    } else {
      editor.update(['dns', 'ipv6'], options.settings.ipv6Enabled);
      editor.update(
        ['dns', 'enhanced-mode'],
        options.settings.dnsEnhancedMode.apiValue,
      );
      editor.update(['dns', 'fake-ip-range'], '198.18.0.1/16');
      if (existingDns.containsKey('listen')) {
        editor.remove(['dns', 'listen']);
      }
      if (!existingDns.containsKey('cache-algorithm')) {
        editor.update(['dns', 'cache-algorithm'], 'arc');
      }
      final existingDefaultNs = existingDns['default-nameserver'];
      if (existingDefaultNs is! YamlList || existingDefaultNs.isEmpty) {
        editor.update(['dns', 'default-nameserver'], ['223.5.5.5', '119.29.29.29']);
      }
      final existingProxyServerNs = existingDns['proxy-server-nameserver'];
      if (existingProxyServerNs is! YamlList || existingProxyServerNs.isEmpty) {
        editor.update(
          ['dns', 'proxy-server-nameserver'],
          ['223.5.5.5', '119.29.29.29'],
        );
      }
      final existingFallback = existingDns['fallback'];
      final hasFallback = existingFallback is YamlList && existingFallback.isNotEmpty;
      final existingNameserver = existingDns['nameserver'];
      final hasForeignDoH = existingNameserver is YamlList &&
          existingNameserver.any((entry) {
            final lower = entry.toString().toLowerCase();
            return lower.contains('1.1.1.1') ||
                lower.contains('8.8.8.8') ||
                lower.contains('8.8.4.4') ||
                lower.contains('9.9.9.9') ||
                lower.contains('dns.google') ||
                lower.contains('cloudflare-dns.com');
          });
      if ((hasFallback || hasForeignDoH) && existingDns['respect-rules'] != true) {
        editor.update(['dns', 'respect-rules'], true);
      }
    }

    // 6. Optional LAN & Mainland China bypass rules + AdBlock rules & rule-providers
    final adBlock = options.settings.adBlock;
    String? adBlockRule;
    if (adBlock.enabled) {
      final preset = adBlock.preset;
      final normalizedAllowlist = AdBlockConfig.normalizeAllowlist(
        adBlock.allowlist,
      ).map((d) => '+.$d').toList();

      final adBlockProvider = wrapAsYamlNode({
        'type': 'http',
        'behavior': 'domain',
        'format': 'mrs',
        'url': wrapAsYamlNode(
          preset.primaryUrl,
          scalarStyle: ScalarStyle.SINGLE_QUOTED,
        ),
        'path': wrapAsYamlNode(
          preset.relativePath,
          scalarStyle: ScalarStyle.SINGLE_QUOTED,
        ),
        'interval': 86400,
      }, collectionStyle: CollectionStyle.BLOCK);

      final allowProvider = normalizedAllowlist.isNotEmpty
          ? wrapAsYamlNode({
              'type': 'inline',
              'behavior': 'domain',
              'payload': wrapAsYamlNode(
                normalizedAllowlist
                    .map(
                      (d) => wrapAsYamlNode(
                        d,
                        scalarStyle: ScalarStyle.SINGLE_QUOTED,
                      ),
                    )
                    .toList(),
                collectionStyle: CollectionStyle.BLOCK,
              ),
            }, collectionStyle: CollectionStyle.BLOCK)
          : null;

      final existingProviders = parsed['rule-providers'];
      if (existingProviders is YamlMap && existingProviders.isNotEmpty) {
        editor.update(['rule-providers', 'pomelo_adblock'], adBlockProvider);
        if (allowProvider != null) {
          editor.update(
            ['rule-providers', 'pomelo_adblock_allow'],
            allowProvider,
          );
        } else if (existingProviders.containsKey('pomelo_adblock_allow')) {
          editor.remove(['rule-providers', 'pomelo_adblock_allow']);
        }
      } else {
        editor.update(
          ['rule-providers'],
          wrapAsYamlNode({
            'pomelo_adblock': adBlockProvider,
            'pomelo_adblock_allow': ?allowProvider,
          }, collectionStyle: CollectionStyle.BLOCK),
        );
      }

      final target = adBlock.rejectAction.mihomoTarget;
      adBlockRule = normalizedAllowlist.isNotEmpty
          ? 'AND,((RULE-SET,pomelo_adblock),(NOT,((RULE-SET,pomelo_adblock_allow)))),$target'
          : 'RULE-SET,pomelo_adblock,$target';
    }

    if (options.settings.bypassLan || adBlockRule != null) {
      final existingRules = parsed['rules'];
      if (existingRules is YamlList || adBlockRule != null) {
        final updatedRules = existingRules is YamlList
            ? existingRules.map((r) => r.toString()).toList()
            : <String>[];
        var modified = false;

        if (options.settings.bypassLan) {
          final hasLanRule = updatedRules.any((r) {
            final upper = r.toUpperCase();
            return upper.contains('GEOIP,LAN') ||
                upper.contains('IP-CIDR,192.168.0.0/16');
          });
          if (!hasLanRule) {
            updatedRules.insertAll(0, const [
              'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
              'IP-CIDR,10.0.0.0/8,DIRECT,no-resolve',
              'IP-CIDR,172.16.0.0/12,DIRECT,no-resolve',
              'IP-CIDR,192.168.0.0/16,DIRECT,no-resolve',
            ]);
            modified = true;
          }

          final hasCnRule = updatedRules.any((r) {
            final upper = r.toUpperCase();
            return upper.contains('GEOIP,CN') ||
                upper.contains('GEOSITE,CN') ||
                (upper.contains('RULE-SET') &&
                    (upper.contains('CN') ||
                        upper.contains('CHINA') ||
                        upper.contains('DIRECT')));
          });
          if (!hasCnRule) {
            var insertIndex = updatedRules.indexWhere(
              (r) => r.trim().toUpperCase().startsWith('MATCH,'),
            );
            String? matchTarget;
            if (insertIndex >= 0) {
              final matchLine = updatedRules[insertIndex].trim();
              final commaIdx = matchLine.indexOf(',');
              if (commaIdx >= 0 && commaIdx + 1 < matchLine.length) {
                matchTarget = matchLine.substring(commaIdx + 1).trim();
              }
            } else {
              insertIndex = updatedRules.length;
            }

            final cnRules = !options.lowMemoryMode
                ? <String>[
                    'DOMAIN-SUFFIX,cn,DIRECT',
                    'GEOSITE,cn,DIRECT',
                    'AND,((GEOSITE,samsung),(GEOIP,CN)),DIRECT',
                    if (matchTarget != null &&
                        matchTarget.isNotEmpty &&
                        matchTarget.toUpperCase() != 'DIRECT' &&
                        matchTarget.toUpperCase() != 'REJECT')
                      'GEOSITE,geolocation-!cn,$matchTarget',
                    'GEOIP,CN,DIRECT',
                  ]
                : _mainlandDirectRules;
            updatedRules.insertAll(insertIndex, cnRules);
            modified = true;
          }
        }

        if (adBlockRule != null) {
          updatedRules.removeWhere(_isPomeloAdBlockRule);
          var adInsertIndex = 0;
          while (adInsertIndex < updatedRules.length &&
              _isLeadingLanDirectRule(updatedRules[adInsertIndex])) {
            adInsertIndex++;
          }
          updatedRules.insert(adInsertIndex, adBlockRule);
          modified = true;
        }

        if (modified) {
          // Use single-quoted block scalars to avoid yaml_edit JSON-escaping '/' as '\/' (which Go yaml.v3 rejects).
          editor.update(
            ['rules'],
            wrapAsYamlNode(
              updatedRules
                  .map(
                    (r) => wrapAsYamlNode(
                      r,
                      scalarStyle: ScalarStyle.SINGLE_QUOTED,
                    ),
                  )
                  .toList(),
              collectionStyle: CollectionStyle.BLOCK,
            ),
          );
        }
      }
    }

    return editor.toString();
  }

  static const Set<String> _privateLanCidrs = {
    '127.0.0.0/8',
    '10.0.0.0/8',
    '172.16.0.0/12',
    '192.168.0.0/16',
  };

  static bool _isLeadingLanDirectRule(String rule) {
    final parts = rule.split(',');
    if (parts.length < 3) return false;
    return parts[0].trim().toUpperCase() == 'IP-CIDR' &&
        parts[2].trim().toUpperCase() == 'DIRECT' &&
        _privateLanCidrs.contains(parts[1].trim());
  }

  static bool _isPomeloAdBlockRule(String rule) {
    final lower = rule.trim().toLowerCase();
    return lower.startsWith('rule-set,pomelo_adblock,') ||
        lower.contains('(rule-set,pomelo_adblock)');
  }

  /// Offloads preview parsing to a background isolate when [rawYaml] is large.
  Future<ParsedProxiesPreview> parseProxiesPreviewAsync(
    String rawYaml, {
    bool isEn = false,
  }) async {
    if (rawYaml.length <= _isolateThresholdBytes) {
      return parseProxiesPreview(rawYaml, isEn: isEn);
    }
    return Isolate.run(
      () => _parseProxiesPreviewEntry((rawYaml: rawYaml, isEn: isEn)),
    );
  }

  /// Offloads runtime YAML generation to a background isolate when [rawYaml] is large.
  Future<String> generateRuntimeYamlAsync(
    String rawYaml,
    RuntimeConfigOptions options, {
    bool isEn = false,
  }) async {
    if (rawYaml.length <= _isolateThresholdBytes) {
      return generateRuntimeYaml(rawYaml, options, isEn: isEn);
    }
    return Isolate.run(
      () => _generateRuntimeYamlEntry((
        rawYaml: rawYaml,
        options: options,
        isEn: isEn,
      )),
    );
  }
}
