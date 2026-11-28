class SubscriptionUserInfo {
  const SubscriptionUserInfo({
    this.uploadBytes = 0,
    this.downloadBytes = 0,
    this.totalBytes = 0,
    this.expireAt,
  });

  final int uploadBytes;
  final int downloadBytes;
  final int totalBytes;
  final DateTime? expireAt;

  int get usedBytes => uploadBytes + downloadBytes;

  double get usedRatio {
    if (totalBytes <= 0) return 0;
    return (usedBytes / totalBytes).clamp(0.0, 1.0);
  }

  bool get isExpired {
    if (expireAt == null) return false;
    return DateTime.now().isAfter(expireAt!);
  }

  /// Parses the standard Clash `subscription-userinfo` HTTP header:
  /// e.g. `upload=1024; download=2048; total=107374182400; expire=1798761600`
  static SubscriptionUserInfo? parseHeader(String? headerValue) {
    if (headerValue == null || headerValue.trim().isEmpty) {
      return null;
    }

    int upload = 0;
    int download = 0;
    int total = 0;
    DateTime? expireAt;
    var matchedAny = false;

    for (final part in headerValue.split(';')) {
      final kv = part.split('=');
      if (kv.length != 2) continue;
      final key = kv[0].trim().toLowerCase();
      final value = int.tryParse(kv[1].trim());
      if (value == null) continue;

      switch (key) {
        case 'upload':
          upload = value;
          matchedAny = true;
        case 'download':
          download = value;
          matchedAny = true;
        case 'total':
          total = value;
          matchedAny = true;
        case 'expire':
          if (value > 0) {
            expireAt = DateTime.fromMillisecondsSinceEpoch(
              value * 1000,
              isUtc: true,
            ).toLocal();
          }
          matchedAny = true;
      }
    }

    if (!matchedAny) return null;
    return SubscriptionUserInfo(
      uploadBytes: upload,
      downloadBytes: download,
      totalBytes: total,
      expireAt: expireAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'uploadBytes': uploadBytes,
        'downloadBytes': downloadBytes,
        'totalBytes': totalBytes,
        'expireAt': expireAt?.millisecondsSinceEpoch,
      };

  factory SubscriptionUserInfo.fromJson(Map<String, dynamic> json) {
    final expireMs = json['expireAt'] as int?;
    return SubscriptionUserInfo(
      uploadBytes: (json['uploadBytes'] as num?)?.toInt() ?? 0,
      downloadBytes: (json['downloadBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      expireAt: expireMs != null
          ? DateTime.fromMillisecondsSinceEpoch(expireMs)
          : null,
    );
  }
}

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.filePath,
    this.url,
    this.updatedAt,
    this.userInfo,
    this.autoUpdateIntervalHours,
    this.nodeCount = 0,
  });

  final String id;
  final String name;
  final String? url;
  final String filePath;
  final DateTime? updatedAt;
  final SubscriptionUserInfo? userInfo;
  final int? autoUpdateIntervalHours;
  final int nodeCount;

  bool get isRemote => url != null && url!.trim().isNotEmpty;

  Profile copyWith({
    String? name,
    String? url,
    String? filePath,
    DateTime? updatedAt,
    SubscriptionUserInfo? userInfo,
    int? autoUpdateIntervalHours,
    int? nodeCount,
  }) {
    return Profile(
      id: id,
      name: name ?? this.name,
      url: url ?? this.url,
      filePath: filePath ?? this.filePath,
      updatedAt: updatedAt ?? this.updatedAt,
      userInfo: userInfo ?? this.userInfo,
      autoUpdateIntervalHours:
          autoUpdateIntervalHours ?? this.autoUpdateIntervalHours,
      nodeCount: nodeCount ?? this.nodeCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'filePath': filePath,
        'updatedAt': updatedAt?.millisecondsSinceEpoch,
        'userInfo': userInfo?.toJson(),
        'autoUpdateIntervalHours': autoUpdateIntervalHours,
        'nodeCount': nodeCount,
      };

  factory Profile.fromJson(Map<String, dynamic> json) {
    final updatedMs = json['updatedAt'] as int?;
    final rawUserInfo = json['userInfo'];
    return Profile(
      id: json['id'] as String,
      name: json['name'] as String,
      url: json['url'] as String?,
      filePath: json['filePath'] as String,
      updatedAt: updatedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(updatedMs)
          : null,
      userInfo: rawUserInfo is Map<String, dynamic>
          ? SubscriptionUserInfo.fromJson(rawUserInfo)
          : null,
      autoUpdateIntervalHours:
          (json['autoUpdateIntervalHours'] as num?)?.toInt(),
      nodeCount: (json['nodeCount'] as num?)?.toInt() ?? 0,
    );
  }
}
