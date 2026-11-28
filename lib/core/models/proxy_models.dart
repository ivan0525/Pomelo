enum ProxyMode {
  rule('rule', '规则', 'Rule'),
  global('global', '全局', 'Global'),
  direct('direct', '直连', 'Direct');

  const ProxyMode(this.apiValue, this.zhLabel, this.enLabel);

  final String apiValue;
  final String zhLabel;
  final String enLabel;

  String modeLabel(bool isEn) => isEn ? enLabel : '$zhLabel $enLabel';

  static ProxyMode fromApi(String? value) {
    final normalized = (value ?? '').toLowerCase();
    for (final mode in ProxyMode.values) {
      if (mode.apiValue == normalized) {
        return mode;
      }
    }
    return ProxyMode.rule;
  }
}

enum ProxyGroupType {
  selector('Selector', '手动选择', 'Manual Select'),
  urlTest('URLTest', '自动测速', 'Auto URL-Test'),
  fallback('Fallback', '故障转移', 'Fallback'),
  loadBalance('LoadBalance', '负载均衡', 'Load Balance'),
  relay('Relay', '链式代理', 'Relay'),
  unknown('Unknown', '其他', 'Other');

  const ProxyGroupType(this.apiType, this.zhDescription, this.enDescription);

  final String apiType;
  final String zhDescription;
  final String enDescription;

  String description(bool isEn) => isEn ? enDescription : zhDescription;

  static ProxyGroupType fromApi(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'selector':
        return ProxyGroupType.selector;
      case 'urltest':
        return ProxyGroupType.urlTest;
      case 'fallback':
        return ProxyGroupType.fallback;
      case 'loadbalance':
        return ProxyGroupType.loadBalance;
      case 'relay':
        return ProxyGroupType.relay;
      default:
        return ProxyGroupType.unknown;
    }
  }

  static bool isGroupType(String? raw) {
    return fromApi(raw) != ProxyGroupType.unknown;
  }
}

class ProxyHistoryEntry {
  const ProxyHistoryEntry({
    required this.time,
    required this.delay,
  });

  final DateTime? time;
  final int delay;

  factory ProxyHistoryEntry.fromJson(Map<String, dynamic> json) {
    return ProxyHistoryEntry(
      time: json['time'] is String ? DateTime.tryParse(json['time'] as String) : null,
      delay: (json['delay'] as num?)?.toInt() ?? 0,
    );
  }
}

class ProxyNode {
  const ProxyNode({
    required this.name,
    required this.type,
    this.udp = false,
    this.server,
    this.port,
    this.now,
    this.all = const [],
    this.history = const [],
    this.hidden = false,
    this.icon,
    this.fixed,
  });

  final String name;
  final String type;
  final bool udp;
  final String? server;
  final int? port;
  final String? now;
  final List<String> all;
  final List<ProxyHistoryEntry> history;
  final bool hidden;
  final String? icon;
  final String? fixed;

  bool get isGroup => ProxyGroupType.isGroupType(type) || all.isNotEmpty;

  ProxyGroupType get groupType => ProxyGroupType.fromApi(type);

  /// Latest non-zero delay in milliseconds, or null if untested/timed out.
  int? get latestDelay {
    if (history.isEmpty) return null;
    final last = history.last.delay;
    return last > 0 ? last : -1;
  }

  String get shortProtocolTag {
    final normalized = type.toLowerCase();
    switch (normalized) {
      case 'hysteria2':
      case 'hy2':
        return 'HY2';
      case 'hysteria':
        return 'HY';
      case 'vless':
        return 'VLESS';
      case 'vmess':
        return 'VMESS';
      case 'trojan':
        return 'Trojan';
      case 'shadowsocks':
      case 'ss':
        return 'SS';
      case 'shadowsocksr':
      case 'ssr':
        return 'SSR';
      case 'tuic':
        return 'TUIC';
      case 'wireguard':
        return 'WG';
      case 'urltest':
      case 'fallback':
        return 'AUTO';
      case 'selector':
        return 'GROUP';
      case 'direct':
        return 'DIRECT';
      case 'reject':
      case 'rejectdrop':
        return 'REJECT';
      default:
        return type.toUpperCase();
    }
  }

  ProxyNode copyWith({
    String? now,
    List<ProxyHistoryEntry>? history,
    String? fixed,
  }) {
    return ProxyNode(
      name: name,
      type: type,
      udp: udp,
      server: server,
      port: port,
      now: now ?? this.now,
      all: all,
      history: history ?? this.history,
      hidden: hidden,
      icon: icon,
      fixed: fixed ?? this.fixed,
    );
  }

  factory ProxyNode.fromJson(String key, Map<String, dynamic> json) {
    final rawAll = json['all'];
    final rawHistory = json['history'];
    return ProxyNode(
      name: (json['name'] as String?) ?? key,
      type: (json['type'] as String?) ?? 'Unknown',
      udp: json['udp'] == true,
      now: json['now'] as String?,
      all: rawAll is List ? rawAll.map((e) => e.toString()).toList() : const [],
      history: rawHistory is List
          ? rawHistory
              .whereType<Map<String, dynamic>>()
              .map(ProxyHistoryEntry.fromJson)
              .toList()
          : const [],
      hidden: json['hidden'] == true,
      icon: json['icon'] as String?,
      fixed: json['fixed'] as String?,
    );
  }
}

class ResolvedOutbound {
  const ResolvedOutbound({
    required this.nodeName,
    required this.nodeType,
    required this.chain,
    this.delay,
  });

  final String nodeName;
  final String nodeType;
  final List<String> chain;
  final int? delay;

  /// Resolves the final leaf proxy node from a starting group name,
  /// safely breaking cycles if any exist in the user's config.
  static ResolvedOutbound? resolve(
    Map<String, ProxyNode> proxies,
    String startGroupName,
  ) {
    final chain = <String>[];
    final visited = <String>{};
    var currentName = startGroupName;

    while (true) {
      if (!visited.add(currentName)) {
        break;
      }
      final node = proxies[currentName];
      if (node == null) {
        if (chain.isEmpty) return null;
        return ResolvedOutbound(
          nodeName: currentName,
          nodeType: 'Unknown',
          chain: chain,
        );
      }

      if (!node.isGroup || node.now == null || node.now!.isEmpty) {
        return ResolvedOutbound(
          nodeName: node.name,
          nodeType: node.type,
          chain: chain,
          delay: node.latestDelay,
        );
      }

      chain.add(node.name);
      currentName = node.now!;
    }

    final fallback = proxies[currentName];
    if (fallback == null) return null;
    return ResolvedOutbound(
      nodeName: fallback.name,
      nodeType: fallback.type,
      chain: chain,
      delay: fallback.latestDelay,
    );
  }
}
