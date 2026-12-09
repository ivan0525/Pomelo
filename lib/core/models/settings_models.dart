import 'proxy_models.dart';

enum ThemePreference {
  light('light'),
  dark('dark'),
  system('system');

  const ThemePreference(this.value);
  final String value;

  static ThemePreference fromValue(String? raw) {
    for (final item in ThemePreference.values) {
      if (item.value == raw) return item;
    }
    return ThemePreference.light;
  }
}

enum PerAppMode {
  /// Selected apps bypass the VPN tunnel (blacklist / exclude mode).
  bypass('bypass'),

  /// Only selected apps go through the VPN tunnel (whitelist / include mode).
  proxyOnly('proxyOnly');

  const PerAppMode(this.value);
  final String value;

  static PerAppMode fromValue(String? raw) {
    for (final item in PerAppMode.values) {
      if (item.value == raw) return item;
    }
    return PerAppMode.bypass;
  }
}

enum DnsEnhancedMode {
  fakeIp('fake-ip'),
  redirHost('redir-host');

  const DnsEnhancedMode(this.apiValue);
  final String apiValue;

  static DnsEnhancedMode fromValue(String? raw) {
    return raw == 'redir-host'
        ? DnsEnhancedMode.redirHost
        : DnsEnhancedMode.fakeIp;
  }
}

enum AppLocalePreference {
  system('system'),
  zh('zh'),
  en('en');

  const AppLocalePreference(this.value);
  final String value;

  static AppLocalePreference fromValue(String? raw) {
    for (final item in AppLocalePreference.values) {
      if (item.value == raw) return item;
    }
    return AppLocalePreference.system;
  }
}

enum AdBlockPreset {
  balanced(
    'balanced',
    fileName: 'pomelo-adblock-balanced.mrs',
    relativePath: './rulesets/pomelo-adblock-balanced.mrs',
    urls: [
      'https://testingcf.jsdelivr.net/gh/TG-Twilight/AWAvenue-Ads-Rule@main/Filters/AWAvenue-Ads-Rule-Clash.mrs',
      'https://fastly.jsdelivr.net/gh/TG-Twilight/AWAvenue-Ads-Rule@main/Filters/AWAvenue-Ads-Rule-Clash.mrs',
      'https://raw.githubusercontent.com/TG-Twilight/AWAvenue-Ads-Rule/main/Filters/AWAvenue-Ads-Rule-Clash.mrs',
    ],
  ),
  strict(
    'strict',
    fileName: 'pomelo-adblock-strict.mrs',
    relativePath: './rulesets/pomelo-adblock-strict.mrs',
    urls: [
      'https://testingcf.jsdelivr.net/gh/Cats-Team/AdRules@main/adrules-mihomo.mrs',
      'https://fastly.jsdelivr.net/gh/Cats-Team/AdRules@main/adrules-mihomo.mrs',
      'https://raw.githubusercontent.com/Cats-Team/AdRules/main/adrules-mihomo.mrs',
    ],
  );

  const AdBlockPreset(
    this.value, {
    required this.fileName,
    required this.relativePath,
    required this.urls,
  });

  final String value;
  final String fileName;
  final String relativePath;
  final List<String> urls;

  String get primaryUrl => urls.first;

  static AdBlockPreset fromValue(String? raw) {
    for (final item in AdBlockPreset.values) {
      if (item.value == raw) return item;
    }
    return AdBlockPreset.balanced;
  }
}

enum AdBlockRejectAction {
  reject('reject', 'REJECT'),
  rejectDrop('reject-drop', 'REJECT-DROP');

  const AdBlockRejectAction(this.value, this.mihomoTarget);

  final String value;
  final String mihomoTarget;

  static AdBlockRejectAction fromValue(String? raw) {
    for (final item in AdBlockRejectAction.values) {
      if (item.value == raw) return item;
    }
    return AdBlockRejectAction.reject;
  }
}

class AdBlockConfig {
  const AdBlockConfig({
    this.enabled = false,
    this.preset = AdBlockPreset.balanced,
    this.allowlist = const [],
    this.rejectAction = AdBlockRejectAction.reject,
  });

  final bool enabled;
  final AdBlockPreset preset;
  final List<String> allowlist;
  final AdBlockRejectAction rejectAction;

  static final RegExp _whitespaceRe = RegExp(r'\s');
  static final RegExp _urlStopRe = RegExp(r'[/?#]');
  static final RegExp _digitsOnlyRe = RegExp(r'^[0-9]+$');
  static final RegExp _validDomainCharsRe = RegExp(r'^[a-z0-9.-]+$');

  static String? normalizeDomain(String raw) {
    var s = raw.trim().toLowerCase();
    if (s.isEmpty || _whitespaceRe.hasMatch(s)) return null;

    if (s.startsWith('http://')) {
      s = s.substring(7);
    } else if (s.startsWith('https://')) {
      s = s.substring(8);
    }

    final stopIdx = s.indexOf(_urlStopRe);
    if (stopIdx >= 0) {
      s = s.substring(0, stopIdx);
    }

    final colonIdx = s.lastIndexOf(':');
    if (colonIdx >= 0) {
      final portPart = s.substring(colonIdx + 1);
      if (portPart.isEmpty || !_digitsOnlyRe.hasMatch(portPart)) {
        return null;
      }
      s = s.substring(0, colonIdx);
    }

    if (s.startsWith('+.')) {
      s = s.substring(2);
    } else if (s.startsWith('*.')) {
      s = s.substring(2);
    } else if (s.startsWith('.')) {
      s = s.substring(1);
    }

    if (s.isEmpty ||
        !s.contains('.') ||
        s.startsWith('.') ||
        s.endsWith('.') ||
        s.contains('..') ||
        !_validDomainCharsRe.hasMatch(s)) {
      return null;
    }
    return s;
  }

  static List<String> normalizeAllowlist(Iterable<String> raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final entry in raw) {
      final normalized = normalizeDomain(entry);
      if (normalized != null && seen.add(normalized)) {
        result.add(normalized);
      }
    }
    return List.unmodifiable(result);
  }

  AdBlockConfig copyWith({
    bool? enabled,
    AdBlockPreset? preset,
    List<String>? allowlist,
    AdBlockRejectAction? rejectAction,
  }) {
    return AdBlockConfig(
      enabled: enabled ?? this.enabled,
      preset: preset ?? this.preset,
      allowlist: allowlist ?? this.allowlist,
      rejectAction: rejectAction ?? this.rejectAction,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'preset': preset.value,
        'allowlist': allowlist,
        'rejectAction': rejectAction.value,
      };

  factory AdBlockConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AdBlockConfig();
    final rawAllowlist = json['allowlist'];
    return AdBlockConfig(
      enabled: json['enabled'] == true,
      preset: AdBlockPreset.fromValue(json['preset'] as String?),
      allowlist: rawAllowlist is List
          ? normalizeAllowlist(rawAllowlist.map((e) => e.toString()))
          : const [],
      rejectAction:
          AdBlockRejectAction.fromValue(json['rejectAction'] as String?),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AdBlockConfig) return false;
    if (enabled != other.enabled ||
        preset != other.preset ||
        rejectAction != other.rejectAction ||
        allowlist.length != other.allowlist.length) {
      return false;
    }
    for (var i = 0; i < allowlist.length; i++) {
      if (allowlist[i] != other.allowlist[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        enabled,
        preset,
        rejectAction,
        Object.hashAll(allowlist),
      );
}

class AppSettings {
  const AppSettings({
    this.theme = ThemePreference.light,
    this.locale = AppLocalePreference.system,
    this.mode = ProxyMode.rule,
    this.delayTestUrl = 'http://www.gstatic.com/generate_204',
    this.tunEnabled = true,
    this.bypassLan = true,
    this.bypassCn = true,
    this.geoAutoUpdate = true,
    this.perAppMode = PerAppMode.bypass,
    this.perAppPackages = const {},
    this.closeConnectionsOnSwitch = true,
    this.ipv6Enabled = false,
    this.snifferEnabled = true,
    this.unifiedDelay = true,
    this.dnsEnhancedMode = DnsEnhancedMode.fakeIp,
    this.mixedPort = 7890,
    this.systemProxyEnabled = false,
    this.launchAtStartup = false,
    this.minimizeToTray = true,
    this.adBlock = const AdBlockConfig(),
  });

  final ThemePreference theme;
  final AppLocalePreference locale;
  final ProxyMode mode;
  final String delayTestUrl;
  final bool tunEnabled;
  final bool bypassLan;
  final bool bypassCn;
  final bool geoAutoUpdate;
  final PerAppMode perAppMode;
  final Set<String> perAppPackages;
  final bool closeConnectionsOnSwitch;
  final bool ipv6Enabled;
  final bool snifferEnabled;
  final bool unifiedDelay;
  final DnsEnhancedMode dnsEnhancedMode;
  final int mixedPort;
  final bool systemProxyEnabled;
  final bool launchAtStartup;
  final bool minimizeToTray;
  final AdBlockConfig adBlock;

  AppSettings copyWith({
    ThemePreference? theme,
    AppLocalePreference? locale,
    ProxyMode? mode,
    String? delayTestUrl,
    bool? tunEnabled,
    bool? bypassLan,
    bool? bypassCn,
    bool? geoAutoUpdate,
    PerAppMode? perAppMode,
    Set<String>? perAppPackages,
    bool? closeConnectionsOnSwitch,
    bool? ipv6Enabled,
    bool? snifferEnabled,
    bool? unifiedDelay,
    DnsEnhancedMode? dnsEnhancedMode,
    int? mixedPort,
    bool? systemProxyEnabled,
    bool? launchAtStartup,
    bool? minimizeToTray,
    AdBlockConfig? adBlock,
  }) {
    return AppSettings(
      theme: theme ?? this.theme,
      locale: locale ?? this.locale,
      mode: mode ?? this.mode,
      delayTestUrl: delayTestUrl ?? this.delayTestUrl,
      tunEnabled: tunEnabled ?? this.tunEnabled,
      bypassLan: bypassLan ?? this.bypassLan,
      bypassCn: bypassCn ?? this.bypassCn,
      geoAutoUpdate: geoAutoUpdate ?? this.geoAutoUpdate,
      perAppMode: perAppMode ?? this.perAppMode,
      perAppPackages: perAppPackages ?? this.perAppPackages,
      closeConnectionsOnSwitch:
          closeConnectionsOnSwitch ?? this.closeConnectionsOnSwitch,
      ipv6Enabled: ipv6Enabled ?? this.ipv6Enabled,
      snifferEnabled: snifferEnabled ?? this.snifferEnabled,
      unifiedDelay: unifiedDelay ?? this.unifiedDelay,
      dnsEnhancedMode: dnsEnhancedMode ?? this.dnsEnhancedMode,
      mixedPort: mixedPort ?? this.mixedPort,
      systemProxyEnabled: systemProxyEnabled ?? this.systemProxyEnabled,
      launchAtStartup: launchAtStartup ?? this.launchAtStartup,
      minimizeToTray: minimizeToTray ?? this.minimizeToTray,
      adBlock: adBlock ?? this.adBlock,
    );
  }

  Map<String, dynamic> toJson() => {
        'theme': theme.value,
        'locale': locale.value,
        'mode': mode.apiValue,
        'delayTestUrl': delayTestUrl,
        'tunEnabled': tunEnabled,
        'bypassLan': bypassLan,
        'bypassCn': bypassCn,
        'geoAutoUpdate': geoAutoUpdate,
        'perAppMode': perAppMode.value,
        'perAppPackages': perAppPackages.toList(),
        'closeConnectionsOnSwitch': closeConnectionsOnSwitch,
        'ipv6Enabled': ipv6Enabled,
        'snifferEnabled': snifferEnabled,
        'unifiedDelay': unifiedDelay,
        'dnsEnhancedMode': dnsEnhancedMode.apiValue,
        'mixedPort': mixedPort,
        'systemProxyEnabled': systemProxyEnabled,
        'launchAtStartup': launchAtStartup,
        'minimizeToTray': minimizeToTray,
        'adBlock': adBlock.toJson(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawPkgs = json['perAppPackages'];
    final rawAdBlock = json['adBlock'];
    final parsedPort = (json['mixedPort'] as num?)?.toInt() ?? 7890;
    return AppSettings(
      theme: ThemePreference.fromValue(json['theme'] as String?),
      locale: AppLocalePreference.fromValue(json['locale'] as String?),
      mode: ProxyMode.fromApi(json['mode'] as String?),
      delayTestUrl: (json['delayTestUrl'] as String?) ??
          'http://www.gstatic.com/generate_204',
      tunEnabled: json['tunEnabled'] != false,
      bypassLan: json['bypassLan'] != false,
      bypassCn: json['bypassCn'] != false,
      geoAutoUpdate: json['geoAutoUpdate'] != false,
      perAppMode: PerAppMode.fromValue(json['perAppMode'] as String?),
      perAppPackages: rawPkgs is List
          ? rawPkgs.map((e) => e.toString()).toSet()
          : const {},
      closeConnectionsOnSwitch: json['closeConnectionsOnSwitch'] != false,
      ipv6Enabled: json['ipv6Enabled'] == true,
      snifferEnabled: json['snifferEnabled'] != false,
      unifiedDelay: json['unifiedDelay'] != false,
      dnsEnhancedMode:
          DnsEnhancedMode.fromValue(json['dnsEnhancedMode'] as String?),
      mixedPort: (parsedPort >= 1024 && parsedPort <= 65535) ? parsedPort : 7890,
      systemProxyEnabled: json['systemProxyEnabled'] == true,
      launchAtStartup: json['launchAtStartup'] == true,
      minimizeToTray: json['minimizeToTray'] != false,
      adBlock: rawAdBlock is Map<String, dynamic>
          ? AdBlockConfig.fromJson(rawAdBlock)
          : (rawAdBlock is Map
              ? AdBlockConfig.fromJson(Map<String, dynamic>.from(rawAdBlock))
              : const AdBlockConfig()),
    );
  }
}
