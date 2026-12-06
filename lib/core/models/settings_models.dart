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
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawPkgs = json['perAppPackages'];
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
    );
  }
}
