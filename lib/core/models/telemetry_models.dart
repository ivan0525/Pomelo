class TrafficSample {
  const TrafficSample({
    required this.upBytesPerSec,
    required this.downBytesPerSec,
  });

  final int upBytesPerSec;
  final int downBytesPerSec;

  factory TrafficSample.fromJson(Map<String, dynamic> json) {
    return TrafficSample(
      upBytesPerSec: (json['up'] as num?)?.toInt() ?? 0,
      downBytesPerSec: (json['down'] as num?)?.toInt() ?? 0,
    );
  }
}

class ConnectionMetadata {
  const ConnectionMetadata({
    required this.network,
    required this.type,
    required this.sourceIP,
    required this.destinationIP,
    required this.sourcePort,
    required this.destinationPort,
    required this.host,
    this.dnsMode,
    this.processPath,
  });

  final String network;
  final String type;
  final String sourceIP;
  final String destinationIP;
  final String sourcePort;
  final String destinationPort;
  final String host;
  final String? dnsMode;
  final String? processPath;

  String get displayTarget {
    final targetHost = host.isNotEmpty ? host : destinationIP;
    return destinationPort.isNotEmpty
        ? '$targetHost:$destinationPort'
        : targetHost;
  }

  factory ConnectionMetadata.fromJson(Map<String, dynamic> json) {
    return ConnectionMetadata(
      network: (json['network'] as String?) ?? '',
      type: (json['type'] as String?) ?? '',
      sourceIP: (json['sourceIP'] as String?) ?? '',
      destinationIP: (json['destinationIP'] as String?) ?? '',
      sourcePort: (json['sourcePort'] ?? '').toString(),
      destinationPort: (json['destinationPort'] ?? '').toString(),
      host: (json['host'] as String?) ?? '',
      dnsMode: json['dnsMode'] as String?,
      processPath: json['processPath'] as String?,
    );
  }
}

class ConnectionItem {
  const ConnectionItem({
    required this.id,
    required this.metadata,
    required this.upload,
    required this.download,
    required this.start,
    required this.chains,
    required this.rule,
    required this.rulePayload,
  });

  final String id;
  final ConnectionMetadata metadata;
  final int upload;
  final int download;
  final DateTime? start;
  final List<String> chains;
  final String rule;
  final String rulePayload;

  int get totalBytes => upload + download;

  String get displayRule {
    if (rulePayload.isEmpty) return rule;
    return '$rule,$rulePayload';
  }

  /// mihomo returns chains from innermost leaf to outermost group;
  /// reverse for human-readable routing order (Group -> Node).
  String get displayChain => chains.reversed.join(' → ');

  factory ConnectionItem.fromJson(Map<String, dynamic> json) {
    final rawMeta = json['metadata'];
    final rawChains = json['chains'];
    return ConnectionItem(
      id: (json['id'] as String?) ?? '',
      metadata: rawMeta is Map<String, dynamic>
          ? ConnectionMetadata.fromJson(rawMeta)
          : const ConnectionMetadata(
              network: '',
              type: '',
              sourceIP: '',
              destinationIP: '',
              sourcePort: '',
              destinationPort: '',
              host: '',
            ),
      upload: (json['upload'] as num?)?.toInt() ?? 0,
      download: (json['download'] as num?)?.toInt() ?? 0,
      start: json['start'] is String
          ? DateTime.tryParse(json['start'] as String)
          : null,
      chains: rawChains is List
          ? rawChains.map((e) => e.toString()).toList()
          : const [],
      rule: (json['rule'] as String?) ?? '',
      rulePayload: (json['rulePayload'] as String?) ?? '',
    );
  }
}

class ConnectionSnapshot {
  const ConnectionSnapshot({
    required this.downloadTotal,
    required this.uploadTotal,
    required this.connections,
    this.memory = 0,
  });

  final int downloadTotal;
  final int uploadTotal;
  final List<ConnectionItem> connections;
  final int memory;

  factory ConnectionSnapshot.fromJson(Map<String, dynamic> json) {
    final rawList = json['connections'];
    return ConnectionSnapshot(
      downloadTotal: (json['downloadTotal'] as num?)?.toInt() ?? 0,
      uploadTotal: (json['uploadTotal'] as num?)?.toInt() ?? 0,
      memory: (json['memory'] as num?)?.toInt() ?? 0,
      connections: rawList is List
          ? rawList
              .whereType<Map<String, dynamic>>()
              .map(ConnectionItem.fromJson)
              .toList()
          : const [],
    );
  }
}

enum MihomoLogLevel {
  debug('debug'),
  info('info'),
  warning('warning'),
  error('error'),
  silent('silent');

  const MihomoLogLevel(this.apiValue);
  final String apiValue;
}

class LogEntry {
  const LogEntry({
    required this.type,
    required this.payload,
    required this.timestamp,
  });

  final String type;
  final String payload;
  final DateTime timestamp;

  factory LogEntry.fromJson(Map<String, dynamic> json) {
    return LogEntry(
      type: (json['type'] as String?) ?? 'info',
      payload: (json['payload'] as String?) ?? '',
      timestamp: DateTime.now(),
    );
  }
}

class RuleProviderItem {
  const RuleProviderItem({
    required this.name,
    required this.behavior,
    required this.vehicleType,
    required this.ruleCount,
    this.format,
    this.updatedAt,
  });

  final String name;
  final String behavior;
  final String vehicleType;
  final int ruleCount;
  final String? format;
  final DateTime? updatedAt;

  factory RuleProviderItem.fromJson(String key, Map<String, dynamic> json) {
    return RuleProviderItem(
      name: (json['name'] as String?) ?? key,
      behavior: (json['behavior'] as String?) ?? '',
      vehicleType: (json['vehicleType'] as String?) ?? '',
      ruleCount: (json['ruleCount'] as num?)?.toInt() ?? 0,
      format: json['format'] as String?,
      updatedAt: json['updatedAt'] is String
          ? DateTime.tryParse(json['updatedAt'] as String)
          : null,
    );
  }
}

class RoutingRuleItem {
  const RoutingRuleItem({
    required this.type,
    required this.payload,
    required this.proxy,
  });

  final String type;
  final String payload;
  final String proxy;

  String get displayText => payload.isEmpty ? type : '$type,$payload';

  factory RoutingRuleItem.fromJson(Map<String, dynamic> json) {
    return RoutingRuleItem(
      type: (json['type'] as String?) ?? '',
      payload: (json['payload'] as String?) ?? '',
      proxy: (json['proxy'] as String?) ?? '',
    );
  }
}
