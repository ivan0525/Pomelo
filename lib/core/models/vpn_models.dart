import 'settings_models.dart';

enum VpnStatus {
  disconnected('disconnected'),
  connecting('connecting'),
  connected('connected'),
  disconnecting('disconnecting'),
  error('error');

  const VpnStatus(this.wireValue);
  final String wireValue;

  static VpnStatus fromWire(String? raw) {
    for (final status in VpnStatus.values) {
      if (status.wireValue == raw) return status;
    }
    return VpnStatus.disconnected;
  }
}

class VpnState {
  const VpnState({
    this.status = VpnStatus.disconnected,
    this.startedAt,
    this.controllerAddress,
    this.controllerSecret,
    this.errorMessage,
  });

  final VpnStatus status;
  final DateTime? startedAt;
  final String? controllerAddress;
  final String? controllerSecret;
  final String? errorMessage;

  bool get isConnected => status == VpnStatus.connected;
  bool get isBusy =>
      status == VpnStatus.connecting || status == VpnStatus.disconnecting;

  factory VpnState.fromMap(Map<Object?, Object?> map) {
    final startedMs = (map['startedAtMs'] as num?)?.toInt();
    return VpnState(
      status: VpnStatus.fromWire(map['status'] as String?),
      startedAt: startedMs != null && startedMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(startedMs)
          : null,
      controllerAddress: map['controllerAddress'] as String?,
      controllerSecret: map['controllerSecret'] as String?,
      errorMessage: map['errorMessage'] as String?,
    );
  }
}

class VpnStartConfig {
  const VpnStartConfig({
    required this.configPath,
    required this.homeDir,
    required this.controllerAddress,
    required this.controllerSecret,
    this.tunEnabled = true,
    this.bypassLan = true,
    this.ipv6Enabled = false,
    this.perAppMode = PerAppMode.bypass,
    this.perAppPackages = const {},
    this.mixedPort = 7890,
    this.systemProxyEnabled = false,
  });

  final String configPath;
  final String homeDir;
  final String controllerAddress;
  final String controllerSecret;
  final bool tunEnabled;
  final bool bypassLan;
  final bool ipv6Enabled;
  final PerAppMode perAppMode;
  final Set<String> perAppPackages;
  final int mixedPort;
  final bool systemProxyEnabled;

  Map<String, dynamic> toMap() => {
        'configPath': configPath,
        'homeDir': homeDir,
        'controllerAddress': controllerAddress,
        'controllerSecret': controllerSecret,
        'tunEnabled': tunEnabled,
        'bypassLan': bypassLan,
        'ipv6Enabled': ipv6Enabled,
        'perAppMode': perAppMode.value,
        'perAppPackages': perAppPackages.toList(),
        'mixedPort': mixedPort,
        'systemProxyEnabled': systemProxyEnabled,
      };
}

class InstalledApp {
  const InstalledApp({
    required this.name,
    required this.packageName,
    this.isSystemApp = false,
  });

  final String name;
  final String packageName;
  final bool isSystemApp;

  factory InstalledApp.fromMap(Map<Object?, Object?> map) {
    return InstalledApp(
      name: (map['name'] as String?) ?? '',
      packageName: (map['packageName'] as String?) ?? '',
      isSystemApp: map['isSystemApp'] == true,
    );
  }
}
