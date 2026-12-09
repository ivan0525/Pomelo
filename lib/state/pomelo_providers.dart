import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api/mihomo_api_client.dart';
import '../core/config/config_generator.dart';
import '../core/models/profile_models.dart';
import '../core/models/proxy_models.dart';
import '../core/models/settings_models.dart';
import '../core/models/telemetry_models.dart';
import '../core/models/vpn_models.dart';
import '../core/platform/desktop_bridge.dart';
import '../core/platform/vpn_bridge.dart';
import '../core/platform/windows_vpn_bridge.dart';
import '../core/services/adblock_rule_service.dart';
import '../core/services/app_update_service.dart';
import '../core/services/subscription_service.dart';
import '../core/storage/pomelo_storage.dart';
import '../l10n/app_strings.dart';

/// Overridden in main() after SharedPreferences.getInstance().
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final pomeloStorageProvider = Provider<PomeloStorage>((ref) {
  return PomeloStorage(ref.watch(sharedPreferencesProvider));
});

final desktopBridgeProvider = Provider<DesktopBridge>((ref) => DesktopBridge());

final vpnBridgeProvider = Provider<VpnBridge>((ref) {
  if (Platform.isWindows) {
    return WindowsVpnBridge(desktopBridge: ref.watch(desktopBridgeProvider));
  }
  return VpnBridge();
});

final configGeneratorProvider = Provider<ConfigGenerator>(
  (ref) => const ConfigGenerator(),
);

final subscriptionServiceProvider = Provider<SubscriptionService>((ref) {
  return SubscriptionService(
    storage: ref.watch(pomeloStorageProvider),
    configGenerator: ref.watch(configGeneratorProvider),
  );
});

final appUpdateServiceProvider = Provider<AppUpdateService>(
  (ref) => AppUpdateService(),
);

final adBlockRuleServiceProvider = Provider<AdBlockRuleService>(
  (ref) => AdBlockRuleService(),
);

final availableWindowsUpdateProvider =
    StateProvider<GithubReleaseUpdateResult?>((ref) => null);

final activeTabProvider = StateProvider<int>((ref) => 0);

/// Settings state backed by SharedPreferences.
class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier(this._storage) : super(_storage.loadSettings());

  final PomeloStorage _storage;

  Future<void> update(AppSettings next) async {
    state = next;
    await _storage.saveSettings(next);
  }

  Future<void> setTheme(ThemePreference theme) =>
      update(state.copyWith(theme: theme));

  Future<void> setLocale(AppLocalePreference locale) =>
      update(state.copyWith(locale: locale));

  Future<void> setMode(ProxyMode mode) => update(state.copyWith(mode: mode));

  Future<void> setTunEnabled(bool value) =>
      update(state.copyWith(tunEnabled: value));

  Future<void> setBypassLan(bool value) =>
      update(state.copyWith(bypassLan: value));

  Future<void> setGeoAutoUpdate(bool value) =>
      update(state.copyWith(geoAutoUpdate: value));

  Future<void> setDelayTestUrl(String url) =>
      update(state.copyWith(delayTestUrl: url.trim()));

  Future<void> setPerAppMode(PerAppMode mode) =>
      update(state.copyWith(perAppMode: mode));

  Future<void> setCloseConnectionsOnSwitch(bool value) =>
      update(state.copyWith(closeConnectionsOnSwitch: value));

  Future<void> setIpv6Enabled(bool value) =>
      update(state.copyWith(ipv6Enabled: value));

  Future<void> setSnifferEnabled(bool value) =>
      update(state.copyWith(snifferEnabled: value));

  Future<void> setUnifiedDelay(bool value) =>
      update(state.copyWith(unifiedDelay: value));

  Future<void> setDnsEnhancedMode(DnsEnhancedMode mode) =>
      update(state.copyWith(dnsEnhancedMode: mode));

  Future<void> setMixedPort(int port) =>
      update(state.copyWith(mixedPort: port));

  Future<void> setSystemProxyEnabled(bool value) =>
      update(state.copyWith(systemProxyEnabled: value));

  Future<void> setLaunchAtStartup(bool value) =>
      update(state.copyWith(launchAtStartup: value));

  Future<void> setMinimizeToTray(bool value) =>
      update(state.copyWith(minimizeToTray: value));

  Future<void> togglePerAppPackage(String pkg) {
    final next = Set<String>.from(state.perAppPackages);
    if (!next.remove(pkg)) {
      next.add(pkg);
    }
    return update(state.copyWith(perAppPackages: next));
  }

  Future<void> setAdBlock(AdBlockConfig config) =>
      update(state.copyWith(adBlock: config));

  Future<void> setAdBlockEnabled(bool enabled) =>
      setAdBlock(state.adBlock.copyWith(enabled: enabled));

  Future<void> setAdBlockPreset(AdBlockPreset preset) =>
      setAdBlock(state.adBlock.copyWith(preset: preset));

  Future<void> addAdBlockAllowlistDomain(String raw) {
    final normalized = AdBlockConfig.normalizeDomain(raw);
    if (normalized == null || state.adBlock.allowlist.contains(normalized)) {
      return Future.value();
    }
    return setAdBlock(
      state.adBlock.copyWith(
        allowlist: [...state.adBlock.allowlist, normalized],
      ),
    );
  }

  Future<void> removeAdBlockAllowlistDomain(String domain) {
    final normalized = AdBlockConfig.normalizeDomain(domain) ?? domain.trim().toLowerCase();
    final next = state.adBlock.allowlist
        .where((d) => d.toLowerCase() != normalized)
        .toList();
    if (next.length == state.adBlock.allowlist.length) {
      return Future.value();
    }
    return setAdBlock(state.adBlock.copyWith(allowlist: next));
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((
  ref,
) {
  return SettingsNotifier(ref.watch(pomeloStorageProvider));
});

/// Profiles state (subscriptions).
class ProfilesState {
  const ProfilesState({
    this.profiles = const [],
    this.activeProfileId,
    this.isBusy = false,
  });

  final List<Profile> profiles;
  final String? activeProfileId;
  final bool isBusy;

  Profile? get activeProfile {
    if (profiles.isEmpty) return null;
    for (final item in profiles) {
      if (item.id == activeProfileId) return item;
    }
    return profiles.first;
  }

  ProfilesState copyWith({
    List<Profile>? profiles,
    String? activeProfileId,
    bool? isBusy,
  }) {
    return ProfilesState(
      profiles: profiles ?? this.profiles,
      activeProfileId: activeProfileId ?? this.activeProfileId,
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

class ProfilesNotifier extends StateNotifier<ProfilesState> {
  ProfilesNotifier(this._storage, this._service, [this._readLocale])
    : super(const ProfilesState()) {
    _init();
  }

  final PomeloStorage _storage;
  final SubscriptionService _service;
  final AppLocalePreference Function()? _readLocale;

  bool get _isEn => AppStrings.current(
    _readLocale?.call() ?? _storage.loadSettings().locale,
  ).isEn;

  Future<void> _init() async {
    final loaded = _storage.loadProfiles();
    final saved = loaded
        .where((p) => p.id != 'prof-demo-1' && p.id != 'prof-demo-2')
        .toList();
    var activeId = _storage.loadActiveProfileId();

    // Clean up legacy seeded demo profiles if they existed from earlier dev builds
    if (saved.length != loaded.length) {
      for (final demo in loaded.where(
        (p) => p.id == 'prof-demo-1' || p.id == 'prof-demo-2',
      )) {
        await _storage.deleteProfileFile(demo.filePath);
      }
      if (activeId == 'prof-demo-1' || activeId == 'prof-demo-2') {
        activeId = saved.isNotEmpty ? saved.first.id : null;
      }
      await _storage.saveProfiles(saved);
      await _storage.saveActiveProfileId(activeId);
    }

    state = ProfilesState(
      profiles: saved,
      activeProfileId: activeId ?? (saved.isNotEmpty ? saved.first.id : null),
    );
  }

  Future<Profile> importUrl({required String url, String? name}) async {
    state = state.copyWith(isBusy: true);
    try {
      final profile = await _service.importFromUrl(
        url: url,
        customName: name,
        isEn: _isEn,
      );
      final updatedList = [profile, ...state.profiles];
      await _storage.saveProfiles(updatedList);
      await _storage.saveActiveProfileId(profile.id);
      state = ProfilesState(
        profiles: updatedList,
        activeProfileId: profile.id,
        isBusy: false,
      );
      return profile;
    } catch (e) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  Future<Profile> refreshProfile(String id) async {
    final target = state.profiles.firstWhere((e) => e.id == id);
    if (!target.isRemote) return target;
    state = state.copyWith(isBusy: true);
    try {
      final refreshed = await _service.importFromUrl(
        url: target.url!,
        customName: target.name,
        existingId: target.id,
        isEn: _isEn,
      );
      final next = state.profiles
          .map((item) => item.id == id ? refreshed : item)
          .toList();
      await _storage.saveProfiles(next);
      state = state.copyWith(profiles: next, isBusy: false);
      return refreshed;
    } catch (e) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  Future<Profile> importLocalYaml({
    required String name,
    required String rawYaml,
  }) async {
    state = state.copyWith(isBusy: true);
    try {
      final profile = await _service.importFromLocalYaml(
        name: name,
        rawYaml: rawYaml,
        isEn: _isEn,
      );
      final updatedList = [profile, ...state.profiles];
      await _storage.saveProfiles(updatedList);
      await _storage.saveActiveProfileId(profile.id);
      state = ProfilesState(
        profiles: updatedList,
        activeProfileId: profile.id,
        isBusy: false,
      );
      return profile;
    } catch (e) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  /// Checks remote profiles whose auto-update interval has elapsed and refreshes them silently.
  /// Returns true if the currently active profile was updated.
  Future<bool> autoRefreshDueProfiles() async {
    if (state.isBusy || state.profiles.isEmpty) return false;
    final now = DateTime.now();
    var activeUpdated = false;
    for (final profile in List<Profile>.from(state.profiles)) {
      if (!profile.isRemote) continue;
      final intervalHours = profile.autoUpdateIntervalHours;
      if (intervalHours == null || intervalHours <= 0) continue;
      final last = profile.updatedAt;
      if (last != null && now.difference(last).inHours < intervalHours) {
        continue;
      }
      try {
        await refreshProfile(profile.id);
        if (profile.id == state.activeProfileId) {
          activeUpdated = true;
        }
      } catch (_) {
        // Silent background failure; keep existing profile intact
      }
    }
    return activeUpdated;
  }

  Future<void> activate(String id) async {
    await _storage.saveActiveProfileId(id);
    state = state.copyWith(activeProfileId: id);
  }

  Future<void> updateProfileMetadata({
    required String id,
    required String name,
    String? url,
    int? autoUpdateIntervalHours,
    bool updateInterval = false,
  }) async {
    final next = state.profiles.map((item) {
      if (item.id != id) return item;
      return Profile(
        id: item.id,
        name: name.trim().isNotEmpty ? name.trim() : item.name,
        url: url != null ? url.trim() : item.url,
        filePath: item.filePath,
        updatedAt: item.updatedAt,
        userInfo: item.userInfo,
        autoUpdateIntervalHours: updateInterval
            ? autoUpdateIntervalHours
            : item.autoUpdateIntervalHours,
        nodeCount: item.nodeCount,
      );
    }).toList();
    await _storage.saveProfiles(next);
    state = state.copyWith(profiles: next);
  }

  Future<void> deleteProfile(String id) async {
    final target = state.profiles.where((e) => e.id == id).firstOrNull;
    if (target == null) return;
    await _storage.deleteProfileFile(target.filePath);
    final next = state.profiles.where((e) => e.id != id).toList();
    final nextActive = state.activeProfileId == id
        ? (next.isNotEmpty ? next.first.id : null)
        : state.activeProfileId;
    await _storage.saveProfiles(next);
    await _storage.saveActiveProfileId(nextActive);
    state = ProfilesState(profiles: next, activeProfileId: nextActive);
  }
}

final profilesProvider = StateNotifierProvider<ProfilesNotifier, ProfilesState>(
  (ref) {
    return ProfilesNotifier(
      ref.watch(pomeloStorageProvider),
      ref.watch(subscriptionServiceProvider),
      () => ref.read(settingsProvider).locale,
    );
  },
);

/// High-frequency runtime telemetry isolated from structural VPN/proxy state
/// so per-second updates only rebuild active speed/timer widgets.
class PomeloTelemetryState {
  const PomeloTelemetryState({
    this.elapsed = Duration.zero,
    this.downBytesPerSec = 0,
    this.upBytesPerSec = 0,
    this.downTotalBytes = 0,
    this.upTotalBytes = 0,
    this.downHistory = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.upHistory = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  });

  final Duration elapsed;
  final int downBytesPerSec;
  final int upBytesPerSec;
  final int downTotalBytes;
  final int upTotalBytes;
  final List<double> downHistory;
  final List<double> upHistory;

  PomeloTelemetryState copyWith({
    Duration? elapsed,
    int? downBytesPerSec,
    int? upBytesPerSec,
    int? downTotalBytes,
    int? upTotalBytes,
    List<double>? downHistory,
    List<double>? upHistory,
  }) {
    return PomeloTelemetryState(
      elapsed: elapsed ?? this.elapsed,
      downBytesPerSec: downBytesPerSec ?? this.downBytesPerSec,
      upBytesPerSec: upBytesPerSec ?? this.upBytesPerSec,
      downTotalBytes: downTotalBytes ?? this.downTotalBytes,
      upTotalBytes: upTotalBytes ?? this.upTotalBytes,
      downHistory: downHistory ?? this.downHistory,
      upHistory: upHistory ?? this.upHistory,
    );
  }
}

final pomeloTelemetryProvider = StateProvider<PomeloTelemetryState>(
  (ref) => const PomeloTelemetryState(),
);

final pomeloConnectionsProvider = StateProvider<List<ConnectionItem>>(
  (ref) => const [],
);

final pomeloLogsProvider = StateProvider<List<LogEntry>>((ref) {
  final s = AppStrings.current(ref.read(settingsProvider).locale);
  return [
    LogEntry(type: 'info', payload: s.coreReadyLog, timestamp: DateTime.now()),
  ];
});

/// Unified runtime dashboard / proxy / telemetry state.
class PomeloRuntimeState {
  const PomeloRuntimeState({
    this.vpnStatus = VpnStatus.disconnected,
    this.coreVersion = 'mihomo v1.19.34',
    this.startedAt,
    this.elapsed = Duration.zero,
    this.downBytesPerSec = 0,
    this.upBytesPerSec = 0,
    this.downTotalBytes = 0,
    this.upTotalBytes = 0,
    this.downHistory = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.upHistory = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.proxies = const {},
    this.groupOrder = const [],
    this.profileNodes = const {},
    this.activeGroupName,
    this.selectedNodeName,
    this.testingNodes = const {},
    this.connections = const [],
    this.logs = const [],
    this.errorMessage,
    this.adBlockBlockedCount = 0,
    this.recentBlockedDomains = const [],
    this.isAdBlockBusy = false,
  });

  final VpnStatus vpnStatus;
  final String coreVersion;
  final DateTime? startedAt;
  final Duration elapsed;
  final int downBytesPerSec;
  final int upBytesPerSec;
  final int downTotalBytes;
  final int upTotalBytes;
  final List<double> downHistory;
  final List<double> upHistory;
  final Map<String, ProxyNode> proxies;
  final List<String> groupOrder;
  final Map<String, List<ProxyNode>> profileNodes;
  final String? activeGroupName;
  final String? selectedNodeName;
  final Set<String> testingNodes;
  final List<ConnectionItem> connections;
  final List<LogEntry> logs;
  final String? errorMessage;
  final int adBlockBlockedCount;
  final List<String> recentBlockedDomains;
  final bool isAdBlockBusy;

  bool get isConnected => vpnStatus == VpnStatus.connected;
  bool get isConnecting => vpnStatus == VpnStatus.connecting;

  String? get primaryGroupName {
    for (final name in groupOrder) {
      final node = proxies[name];
      if (node != null && node.groupType == ProxyGroupType.selector) {
        return name;
      }
    }
    return groupOrder.isNotEmpty ? groupOrder.first : null;
  }

  ResolvedOutbound? get primaryOutbound {
    final group = primaryGroupName;
    if (group == null) return null;
    return ResolvedOutbound.resolve(proxies, group);
  }

  String? get activeLeafNodeName {
    if (selectedNodeName != null && selectedNodeName!.isNotEmpty) {
      final selected = proxies[selectedNodeName!];
      if (selected == null || PomeloController.isRealLeafNode(selected)) {
        return selectedNodeName;
      }
    }
    final name = primaryOutbound?.nodeName;
    if (name == null || name.isEmpty) return null;
    if (PomeloController._virtualNodeNames.contains(name.toUpperCase())) {
      return null;
    }
    final node = proxies[name];
    if (node != null && !PomeloController.isRealLeafNode(node)) return null;
    return name;
  }

  /// The single strategy group that should visually own the active highlight
  /// in the Proxies page (so only one group & one tile is highlighted at a time).
  String? get highlightedGroupName {
    if (activeGroupName != null && proxies.containsKey(activeGroupName)) {
      return activeGroupName;
    }
    final chain = primaryOutbound?.chain;
    if (chain != null && chain.isNotEmpty && proxies.containsKey(chain.last)) {
      return chain.last;
    }
    return primaryGroupName;
  }

  PomeloRuntimeState copyWith({
    VpnStatus? vpnStatus,
    String? coreVersion,
    DateTime? startedAt,
    bool clearStartedAt = false,
    Duration? elapsed,
    int? downBytesPerSec,
    int? upBytesPerSec,
    int? downTotalBytes,
    int? upTotalBytes,
    List<double>? downHistory,
    List<double>? upHistory,
    Map<String, ProxyNode>? proxies,
    List<String>? groupOrder,
    Map<String, List<ProxyNode>>? profileNodes,
    String? activeGroupName,
    bool clearActiveGroup = false,
    String? selectedNodeName,
    bool clearSelectedNode = false,
    Set<String>? testingNodes,
    List<ConnectionItem>? connections,
    List<LogEntry>? logs,
    String? errorMessage,
    bool clearError = false,
    int? adBlockBlockedCount,
    List<String>? recentBlockedDomains,
    bool? isAdBlockBusy,
  }) {
    return PomeloRuntimeState(
      vpnStatus: vpnStatus ?? this.vpnStatus,
      coreVersion: coreVersion ?? this.coreVersion,
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
      elapsed: elapsed ?? this.elapsed,
      downBytesPerSec: downBytesPerSec ?? this.downBytesPerSec,
      upBytesPerSec: upBytesPerSec ?? this.upBytesPerSec,
      downTotalBytes: downTotalBytes ?? this.downTotalBytes,
      upTotalBytes: upTotalBytes ?? this.upTotalBytes,
      downHistory: downHistory ?? this.downHistory,
      upHistory: upHistory ?? this.upHistory,
      proxies: proxies ?? this.proxies,
      groupOrder: groupOrder ?? this.groupOrder,
      profileNodes: profileNodes ?? this.profileNodes,
      activeGroupName: clearActiveGroup
          ? null
          : (activeGroupName ?? this.activeGroupName),
      selectedNodeName: clearSelectedNode
          ? null
          : (selectedNodeName ?? this.selectedNodeName),
      testingNodes: testingNodes ?? this.testingNodes,
      connections: connections ?? this.connections,
      logs: logs ?? this.logs,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      adBlockBlockedCount: adBlockBlockedCount ?? this.adBlockBlockedCount,
      recentBlockedDomains: recentBlockedDomains ?? this.recentBlockedDomains,
      isAdBlockBusy: isAdBlockBusy ?? this.isAdBlockBusy,
    );
  }
}

class PomeloController extends StateNotifier<PomeloRuntimeState> {
  PomeloController(this._ref)
    : super(_initialState(_ref.read(settingsProvider).locale)) {
    _listenNativeVpn();
    _syncExistingNativeVpn();
    _listenActiveProfile();
  }

  AppStrings get _s => AppStrings.current(_ref.read(settingsProvider).locale);

  Future<void> _syncExistingNativeVpn() async {
    try {
      final current = await _ref.read(vpnBridgeProvider).getVpnState();
      if (!mounted) return;
      if (current.status == VpnStatus.connected &&
          current.controllerAddress != null &&
          current.controllerSecret != null &&
          !state.isConnected) {
        await _attachLiveMihomo(
          current.controllerAddress!,
          current.controllerSecret!,
          startedAt: current.startedAt ?? DateTime.now(),
        );
      }
    } catch (_) {
      // Non-mobile / test environment
    }
  }

  /// Synchronizes Dart state and WebSocket streams with native VPN state when returning from background.
  Future<void> syncOnAppResume() async {
    _isForegroundActive = true;
    try {
      final current = await _ref.read(vpnBridgeProvider).getVpnState();
      if (!mounted) return;
      if (current.status == VpnStatus.connected &&
          current.controllerAddress != null &&
          current.controllerSecret != null) {
        if (!state.isConnected || _apiClient == null) {
          await _attachLiveMihomo(
            current.controllerAddress!,
            current.controllerSecret!,
            startedAt: current.startedAt ?? DateTime.now(),
          );
        } else {
          _startLiveTrafficAndTimer();
          if (_inspectorListeners > 0) {
            _startInspectorStreams();
          } else if (_shouldWatchConnections) {
            _startConnectionsStream();
          }
        }
      } else if (current.status == VpnStatus.disconnected &&
          (state.isConnected || state.isConnecting)) {
        _detachStreams();
        _resetTelemetryAndConnections();
        state = state.copyWith(
          vpnStatus: VpnStatus.disconnected,
          clearStartedAt: true,
          elapsed: Duration.zero,
          downBytesPerSec: 0,
          upBytesPerSec: 0,
          adBlockBlockedCount: 0,
          recentBlockedDomains: const [],
        );
      }
    } catch (_) {
      // Non-mobile / test environment
    }
  }

  final Ref _ref;
  MihomoApiClient? _apiClient;
  StreamSubscription<VpnState>? _vpnStateSub;
  StreamSubscription<TrafficSample>? _trafficSub;
  StreamSubscription<ConnectionSnapshot>? _connSub;
  StreamSubscription<LogEntry>? _logSub;
  Timer? _tickTimer;
  ({String profileId, String nodeName})? _pendingNodeSelection;
  bool _isForegroundActive = true;
  int _inspectorListeners = 0;
  int _activeMixedPort = 7890;
  String? _activeControllerAddress;
  String? _activeControllerSecret;
  final Set<String> _seenBlockedConnectionIds = {};
  final Map<String, ({int mtimeMs, int size, ParsedProxiesPreview preview})>
  _parsedPreviewCache = {};

  static const int _maxRecentBlockedDomains = 30;

  static bool isAdBlockConnection(ConnectionItem conn) {
    final hasRejectChain = conn.chains.any((c) {
      final upper = c.toUpperCase();
      return upper == 'REJECT' || upper == 'REJECT-DROP';
    });
    if (!hasRejectChain) return false;
    final rule = conn.rule.toLowerCase();
    final payload = conn.rulePayload.toLowerCase();
    return rule.contains('pomelo_adblock') ||
        payload.contains('pomelo_adblock');
  }

  void recordConnectionsForAdBlock(List<ConnectionItem> connections) {
    var addedCount = 0;
    List<String>? nextRecent;
    for (final conn in connections) {
      if (!isAdBlockConnection(conn)) continue;
      if (conn.id.isNotEmpty && !_seenBlockedConnectionIds.add(conn.id)) {
        continue;
      }
      addedCount++;
      final host = AdBlockConfig.normalizeDomain(conn.metadata.host);
      if (host != null) {
        nextRecent ??= List<String>.from(state.recentBlockedDomains);
        nextRecent.remove(host);
        nextRecent.insert(0, host);
        if (nextRecent.length > _maxRecentBlockedDomains) {
          nextRecent.removeRange(_maxRecentBlockedDomains, nextRecent.length);
        }
      }
    }
    if (addedCount > 0) {
      state = state.copyWith(
        adBlockBlockedCount: state.adBlockBlockedCount + addedCount,
        recentBlockedDomains: nextRecent ?? state.recentBlockedDomains,
      );
    }
  }

  void _resetTelemetryAndConnections() {
    _seenBlockedConnectionIds.clear();
    _ref.read(pomeloTelemetryProvider.notifier).state =
        const PomeloTelemetryState();
    _ref.read(pomeloConnectionsProvider.notifier).state = const [];
  }

  bool get _shouldWatchConnections =>
      _inspectorListeners > 0 || _ref.read(settingsProvider).adBlock.enabled;

  void _syncConnectionsStream() {
    if (!state.isConnected || _apiClient == null || !_isForegroundActive) {
      return;
    }
    if (_shouldWatchConnections) {
      _startConnectionsStream();
    } else {
      _connSub?.cancel();
      _connSub = null;
    }
  }

  /// Pauses/resumes polling and WebSocket telemetry when app moves between
  /// foreground and background to minimize idle wakeups and battery drain.
  void setForegroundActive(bool active) {
    if (_isForegroundActive == active) return;
    _isForegroundActive = active;
    if (!active) {
      _pauseLiveStreams();
    } else if (state.isConnected && _apiClient != null) {
      _startLiveTrafficAndTimer();
      if (_inspectorListeners > 0) {
        _startInspectorStreams();
      } else if (_shouldWatchConnections) {
        _startConnectionsStream();
      }
    }
  }

  /// Starts streaming `/connections` and `/logs` only while the inspector sheet is open.
  void beginInspectingTelemetry() {
    _inspectorListeners++;
    if (_inspectorListeners == 1 &&
        state.isConnected &&
        _apiClient != null &&
        _isForegroundActive) {
      _startInspectorStreams();
    }
  }

  /// Stops streaming `/connections` and `/logs` once no inspector sheet is open.
  void endInspectingTelemetry() {
    if (_inspectorListeners > 0) {
      _inspectorListeners--;
    }
    if (_inspectorListeners == 0) {
      if (!_ref.read(settingsProvider).adBlock.enabled) {
        _connSub?.cancel();
        _connSub = null;
      }
      _logSub?.cancel();
      _logSub = null;
    }
  }

  Future<ParsedProxiesPreview?> _readParsedPreviewFromFile(
    String filePath,
  ) async {
    try {
      final file = File(filePath);
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.notFound) return null;
      final isEn = _s.isEn;
      final key = '$filePath|$isEn';
      final mtimeMs = stat.modified.millisecondsSinceEpoch;
      final cached = _parsedPreviewCache[key];
      if (cached != null &&
          cached.mtimeMs == mtimeMs &&
          cached.size == stat.size) {
        return cached.preview;
      }
      final rawYaml = await file.readAsString();
      final preview = await _ref
          .read(configGeneratorProvider)
          .parseProxiesPreviewAsync(rawYaml, isEn: isEn);
      if (_parsedPreviewCache.length >= 24) {
        _parsedPreviewCache.clear();
      }
      _parsedPreviewCache[key] = (
        mtimeMs: mtimeMs,
        size: stat.size,
        preview: preview,
      );
      return preview;
    } catch (_) {
      return null;
    }
  }

  static const _virtualNodeNames = {
    'DIRECT',
    'REJECT',
    'REJECT-DROP',
    'COMPATIBLE',
    'PASS',
    'PASS-RULE',
    'DNS',
  };

  static const _virtualNodeTypes = {
    'direct',
    'reject',
    'rejectdrop',
    'reject-drop',
    'compatible',
    'pass',
    'passrule',
    'pass-rule',
    'dns',
    'provider',
  };

  static bool isRealLeafNode(ProxyNode node) {
    if (node.isGroup) return false;
    if (_virtualNodeNames.contains(node.name.toUpperCase())) return false;
    if (_virtualNodeTypes.contains(node.type.toLowerCase())) return false;
    return true;
  }

  static PomeloRuntimeState _initialState(AppLocalePreference localePref) {
    final s = AppStrings.current(localePref);
    return PomeloRuntimeState(
      vpnStatus: VpnStatus.disconnected,
      logs: [
        LogEntry(
          type: 'info',
          payload: s.coreReadyLog,
          timestamp: DateTime.now(),
        ),
      ],
    );
  }

  String _profilesSignature(List<Profile> profiles) {
    return profiles
        .map(
          (p) =>
              '${p.id}:${p.updatedAt?.millisecondsSinceEpoch ?? 0}:${p.filePath}',
        )
        .join('|');
  }

  void _listenActiveProfile() {
    // Load initial profile nodes across all imported profiles
    final initialProfilesState = _ref.read(profilesProvider);
    if (initialProfilesState.profiles.isNotEmpty) {
      _syncAllProfileNodes(initialProfilesState.profiles);
    }
    final currentProfile = initialProfilesState.activeProfile;
    if (currentProfile != null) {
      _loadProxiesFromProfile(currentProfile);
    }

    // Whenever profiles change or update (import, switch, refresh, delete),
    // immediately reflect all subscriptions' real nodes in the Proxies page.
    _ref.listen<ProfilesState>(profilesProvider, (previous, next) {
      final prevSig = _profilesSignature(previous?.profiles ?? const []);
      final nextSig = _profilesSignature(next.profiles);
      if (prevSig != nextSig) {
        unawaited(_syncAllProfileNodes(next.profiles));
      }

      final prevActive = previous?.activeProfile;
      final nextActive = next.activeProfile;
      if (nextActive == null) {
        if (!state.isConnected) {
          state = state.copyWith(
            proxies: const {},
            groupOrder: const [],
            clearActiveGroup: true,
            clearSelectedNode: true,
          );
        }
        return;
      }

      final changed =
          prevActive == null ||
          prevActive.id != nextActive.id ||
          prevActive.updatedAt != nextActive.updatedAt ||
          prevActive.filePath != nextActive.filePath;
      if (changed && !state.isConnected) {
        _loadProxiesFromProfile(nextActive);
      }
    });
  }

  Future<void> _syncAllProfileNodes(List<Profile> profiles) async {
    final nextMap = <String, List<ProxyNode>>{};

    for (final profile in profiles) {
      final existingList = state.profileNodes[profile.id] ?? const [];
      final prevByName = {for (final n in existingList) n.name: n};
      final preview = await _readParsedPreviewFromFile(profile.filePath);
      if (preview == null) {
        nextMap[profile.id] = existingList;
        continue;
      }
      final nodes = preview.leafOrder
          .map((name) => preview.proxies[name])
          .whereType<ProxyNode>()
          .where(isRealLeafNode)
          .map((node) {
            final cached = prevByName[node.name];
            if (cached != null && cached.history.isNotEmpty) {
              return node.copyWith(history: cached.history);
            }
            return node;
          })
          .toList();
      nextMap[profile.id] = nodes;
    }

    if (!mounted) return;
    state = state.copyWith(profileNodes: nextMap);
  }

  String? _primaryGroupIn(
    List<String> groupOrder,
    Map<String, ProxyNode> proxies,
  ) {
    for (final name in groupOrder) {
      final node = proxies[name];
      if (node != null && node.groupType == ProxyGroupType.selector) {
        return name;
      }
    }
    return groupOrder.isNotEmpty ? groupOrder.first : null;
  }

  Future<void> _loadProxiesFromProfile(Profile profile) async {
    try {
      final preview = await _readParsedPreviewFromFile(profile.filePath);
      if (preview == null || !mounted) return;

      final updatedProxies = Map<String, ProxyNode>.from(preview.proxies);
      final primaryGroup = _primaryGroupIn(preview.groupOrder, updatedProxies);

      String? desiredNode;
      final pending = _pendingNodeSelection;
      if (pending != null && pending.profileId == profile.id) {
        desiredNode = pending.nodeName;
      } else if (state.selectedNodeName != null &&
          updatedProxies[state.selectedNodeName!] != null &&
          isRealLeafNode(updatedProxies[state.selectedNodeName!]!)) {
        desiredNode = state.selectedNodeName;
      }

      if (desiredNode != null && primaryGroup != null) {
        final hops = _findSelectionPath(
          updatedProxies,
          primaryGroup,
          desiredNode,
        );
        for (final hop in hops) {
          final group = updatedProxies[hop.group];
          if (group != null) {
            final isAuto =
                group.groupType == ProxyGroupType.urlTest ||
                group.groupType == ProxyGroupType.fallback;
            updatedProxies[hop.group] = group.copyWith(
              now: hop.member,
              fixed: isAuto ? hop.member : group.fixed,
            );
          }
        }
      } else if (primaryGroup != null) {
        final resolved = ResolvedOutbound.resolve(updatedProxies, primaryGroup);
        final resolvedNode = resolved != null
            ? updatedProxies[resolved.nodeName]
            : null;
        if (resolvedNode != null && isRealLeafNode(resolvedNode)) {
          desiredNode = resolvedNode.name;
        }
      }

      final nextActiveGroup = preview.groupOrder.contains(state.activeGroupName)
          ? state.activeGroupName
          : (preview.groupOrder.isNotEmpty ? preview.groupOrder.first : null);
      state = state.copyWith(
        proxies: updatedProxies,
        groupOrder: preview.groupOrder,
        activeGroupName: nextActiveGroup,
        selectedNodeName: desiredNode,
        clearSelectedNode: desiredNode == null,
      );
    } catch (_) {
      // Keep previous proxies if YAML read fails
    }
  }

  void _listenNativeVpn() {
    try {
      final bridge = _ref.read(vpnBridgeProvider);
      _vpnStateSub = bridge.watchVpnState().listen(
        (vpnState) {
          if (vpnState.status == VpnStatus.connected &&
              vpnState.controllerAddress != null &&
              vpnState.controllerSecret != null) {
            _attachLiveMihomo(
              vpnState.controllerAddress!,
              vpnState.controllerSecret!,
              startedAt: vpnState.startedAt ?? DateTime.now(),
            );
          } else if (vpnState.status == VpnStatus.disconnected) {
            _detachStreams();
            _resetTelemetryAndConnections();
            state = state.copyWith(
              vpnStatus: VpnStatus.disconnected,
              clearStartedAt: true,
              elapsed: Duration.zero,
              downBytesPerSec: 0,
              upBytesPerSec: 0,
              adBlockBlockedCount: 0,
              recentBlockedDomains: const [],
            );
          } else if (vpnState.status == VpnStatus.error) {
            state = state.copyWith(
              vpnStatus: VpnStatus.error,
              errorMessage: vpnState.errorMessage,
            );
          }
        },
        onError: (_) {
          // Running on non-mobile/test environment without native EventChannel
        },
      );
    } catch (_) {}
  }

  /// Toggles VPN connection. Returns a user-facing status message for Toast feedback.
  Future<String> toggleConnection() async {
    if (state.isConnecting) return _s.startingInProgress;

    if (state.isConnected) {
      return disconnect();
    }
    bool shouldDisconnect = false;
    try {
      final nativeState = await _ref.read(vpnBridgeProvider).getVpnState();
      shouldDisconnect =
          nativeState.status == VpnStatus.connected ||
          nativeState.status == VpnStatus.connecting;
    } catch (_) {}
    if (shouldDisconnect) {
      return disconnect();
    }
    return connect();
  }

  Future<void> _ensureBundledGeoAssets(Directory homeDir) async {
    for (final fileName in const ['geoip.metadb', 'geosite.dat']) {
      final target = File(p.join(homeDir.path, fileName));
      if (await target.exists() && await target.length() > 0) continue;
      try {
        final data = await rootBundle.load('assets/geo/$fileName');
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final tmp = File('${target.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(target.path);
      } catch (_) {
        // Fall back to mihomo auto-download if bundled asset is unavailable
      }
    }
  }

  Future<String> connect() async {
    final profile = _ref.read(profilesProvider).activeProfile;
    if (profile == null) {
      return _s.importProfileFirst;
    }

    state = state.copyWith(vpnStatus: VpnStatus.connecting, clearError: true);

    final settings = _ref.read(settingsProvider);
    final bridge = _ref.read(vpnBridgeProvider);
    final storage = _ref.read(pomeloStorageProvider);
    final generator = _ref.read(configGeneratorProvider);

    try {
      final permitted = await bridge.prepareVpnPermission();
      if (!permitted) {
        state = state.copyWith(vpnStatus: VpnStatus.disconnected);
        return _s.vpnPermissionCancelled;
      }

      if (Platform.isAndroid && !storage.loadNotificationPrompted()) {
        await storage.saveNotificationPrompted(true);
        try {
          await bridge.requestNotificationPermission();
        } catch (_) {}
      }

      final sharedDir = await bridge.getSharedContainerDir();
      final homeDir = await storage.resolveHomeDir(
        sharedContainerDir: sharedDir,
      );
      await _ensureBundledGeoAssets(homeDir);

      var effectiveSettings = settings;
      if (settings.adBlock.enabled) {
        final hasCache = await AdBlockRuleService.hasValidCache(
          homeDir,
          settings.adBlock.preset,
        );
        if (!hasCache) {
          try {
            await _ref
                .read(adBlockRuleServiceProvider)
                .ensureRuleSet(homeDir, settings.adBlock.preset);
          } catch (e) {
            final logsNotifier = _ref.read(pomeloLogsProvider.notifier);
            logsNotifier.state = [
              LogEntry(
                type: 'warning',
                payload: _s.adBlockConnectFallbackLog(e),
                timestamp: DateTime.now(),
              ),
              ...logsNotifier.state,
            ];
            effectiveSettings = settings.copyWith(
              adBlock: settings.adBlock.copyWith(enabled: false),
            );
          }
        }
      }

      final rawFile = File(profile.filePath);
      if (!await rawFile.exists()) {
        state = state.copyWith(vpnStatus: VpnStatus.disconnected);
        return _s.profileFileMissing;
      }
      final rawYaml = await rawFile.readAsString();

      final port = await ConfigGenerator.pickAvailablePort();
      final effectiveMixedPort =
          await ConfigGenerator.pickAvailablePortOrPreferred(
            settings.mixedPort,
          );
      _activeMixedPort = effectiveMixedPort;
      final secret = ConfigGenerator.generateSecret();
      final controllerAddr = '127.0.0.1:$port';

      final runtimeYaml = await generator.generateRuntimeYamlAsync(
        rawYaml,
        RuntimeConfigOptions(
          controllerAddress: controllerAddr,
          controllerSecret: secret,
          settings: effectiveSettings.copyWith(mixedPort: effectiveMixedPort),
          lowMemoryMode: Platform.isIOS,
          desktopTunMode: Platform.isWindows,
        ),
        isEn: _s.isEn,
      );
      final runtimeFile = File(p.join(homeDir.path, 'runtime.yaml'));
      await runtimeFile.writeAsString(runtimeYaml);

      await bridge.startVpn(
        VpnStartConfig(
          configPath: runtimeFile.path,
          homeDir: homeDir.path,
          controllerAddress: controllerAddr,
          controllerSecret: secret,
          tunEnabled: settings.tunEnabled,
          bypassLan: settings.bypassLan,
          ipv6Enabled: settings.ipv6Enabled,
          perAppMode: settings.perAppMode,
          perAppPackages: settings.perAppPackages,
          mixedPort: effectiveMixedPort,
          systemProxyEnabled: settings.systemProxyEnabled,
        ),
      );

      // Wait for native mihomo core to signal connected or error (up to 60s to allow first-time GeoIP download).
      for (var i = 0; i < 600; i++) {
        if (state.vpnStatus != VpnStatus.connecting) break;
        await Future.delayed(const Duration(milliseconds: 100));
      }
      if (state.vpnStatus == VpnStatus.connecting) {
        unawaited(bridge.stopVpn().catchError((_) {}));
        state = state.copyWith(
          vpnStatus: VpnStatus.error,
          errorMessage: _s.coreStartTimeout,
        );
        return _s.coreStartTimeoutToast;
      }
      if (state.vpnStatus == VpnStatus.error) {
        return _s.connectFailed(state.errorMessage ?? 'Unknown');
      }
      if (settings.tunEnabled) return _s.connectedTunReady;
      if (Platform.isWindows && settings.systemProxyEnabled) {
        return _s.connectedSystemProxyReady;
      }
      return _s.connectedHttpReady;
    } on MissingPluginException {
      state = state.copyWith(vpnStatus: VpnStatus.disconnected);
      return _s.platformUnsupported;
    } catch (e) {
      state = state.copyWith(vpnStatus: VpnStatus.error, errorMessage: '$e');
      return _s.startFailed(e);
    }
  }

  Future<String> disconnect() async {
    _detachStreams();
    try {
      await _ref.read(vpnBridgeProvider).stopVpn();
    } catch (_) {}

    _resetTelemetryAndConnections();
    state = state.copyWith(
      vpnStatus: VpnStatus.disconnected,
      clearStartedAt: true,
      elapsed: Duration.zero,
      downBytesPerSec: 0,
      upBytesPerSec: 0,
      downHistory: List.filled(16, 0.0),
      upHistory: List.filled(16, 0.0),
      adBlockBlockedCount: 0,
      recentBlockedDomains: const [],
    );
    return _s.disconnectedToast;
  }

  Future<Directory> _resolveHomeDir() async {
    String? sharedDir;
    try {
      sharedDir = await _ref.read(vpnBridgeProvider).getSharedContainerDir();
    } catch (_) {}
    return _ref
        .read(pomeloStorageProvider)
        .resolveHomeDir(sharedContainerDir: sharedDir);
  }

  /// Regenerates `runtime.yaml` and hot-reloads it into the running mihomo core
  /// via `PUT /configs?force=true` without dropping the VPN tunnel.
  Future<bool> reloadRuntimeConfigIfConnected() async {
    if (!state.isConnected ||
        _apiClient == null ||
        _activeControllerAddress == null ||
        _activeControllerSecret == null) {
      return false;
    }
    final profile = _ref.read(profilesProvider).activeProfile;
    if (profile == null) return false;
    final rawFile = File(profile.filePath);
    if (!await rawFile.exists()) return false;

    final homeDir = await _resolveHomeDir();
    final rawYaml = await rawFile.readAsString();
    final settings = _ref.read(settingsProvider);

    int? liveTunFd;
    if (!Platform.isWindows) {
      try {
        final liveCfg = await _apiClient!.getConfigs();
        final tun = liveCfg['tun'];
        if (tun is Map) {
          final fd = (tun['file-descriptor'] as num?)?.toInt();
          if (fd != null && fd > 0) {
            liveTunFd = fd;
          }
        }
      } catch (_) {}
    }

    final runtimeYaml = await _ref
        .read(configGeneratorProvider)
        .generateRuntimeYamlAsync(
          rawYaml,
          RuntimeConfigOptions(
            controllerAddress: _activeControllerAddress!,
            controllerSecret: _activeControllerSecret!,
            settings: settings.copyWith(mixedPort: _activeMixedPort),
            tunFileDescriptor: liveTunFd,
            lowMemoryMode: Platform.isIOS,
            desktopTunMode: Platform.isWindows,
          ),
          isEn: _s.isEn,
        );

    final runtimeFile = File(p.join(homeDir.path, 'runtime.yaml'));
    final tmpFile = File('${runtimeFile.path}.tmp');
    await tmpFile.writeAsString(runtimeYaml, flush: true);
    await tmpFile.rename(runtimeFile.path);

    await _apiClient!.reloadConfig(runtimeFile.path, force: true);
    return true;
  }

  Future<String> toggleAdBlock(bool enabled) async {
    if (state.isAdBlockBusy) return _s.startingInProgress;
    state = state.copyWith(isAdBlockBusy: true);
    try {
      if (enabled) {
        final homeDir = await _resolveHomeDir();
        final preset = _ref.read(settingsProvider).adBlock.preset;
        await _ref
            .read(adBlockRuleServiceProvider)
            .ensureRuleSet(homeDir, preset);
        await _ref.read(settingsProvider.notifier).setAdBlockEnabled(true);
      } else {
        await _ref.read(settingsProvider.notifier).setAdBlockEnabled(false);
      }
      await reloadRuntimeConfigIfConnected();
      _syncConnectionsStream();
      return _s.adBlockToggled(enabled);
    } on AdBlockRuleException catch (e) {
      return _s.adBlockDownloadFailed(e.message);
    } catch (e) {
      return _s.adBlockDownloadFailed(e);
    } finally {
      if (mounted) {
        state = state.copyWith(isAdBlockBusy: false);
      }
    }
  }

  Future<String> changeAdBlockPreset(AdBlockPreset preset) async {
    if (state.isAdBlockBusy) return _s.startingInProgress;
    final current = _ref.read(settingsProvider).adBlock;
    if (current.preset == preset) {
      return _s.adBlockPresetSwitched(_s.adBlockPresetLabel(preset));
    }
    state = state.copyWith(isAdBlockBusy: true);
    try {
      if (current.enabled) {
        final homeDir = await _resolveHomeDir();
        await _ref
            .read(adBlockRuleServiceProvider)
            .ensureRuleSet(homeDir, preset);
      }
      await _ref.read(settingsProvider.notifier).setAdBlockPreset(preset);
      if (current.enabled) {
        await reloadRuntimeConfigIfConnected();
      }
      return _s.adBlockPresetSwitched(_s.adBlockPresetLabel(preset));
    } on AdBlockRuleException catch (e) {
      return _s.adBlockDownloadFailed(e.message);
    } catch (e) {
      return _s.adBlockDownloadFailed(e);
    } finally {
      if (mounted) {
        state = state.copyWith(isAdBlockBusy: false);
      }
    }
  }

  Future<String> addAdBlockAllowlistDomain(String raw) async {
    final normalized = AdBlockConfig.normalizeDomain(raw);
    if (normalized == null) {
      return _s.adBlockInvalidDomain;
    }
    final current = _ref.read(settingsProvider).adBlock;
    if (current.allowlist.contains(normalized)) {
      return _s.adBlockDomainAlreadyAllowed(normalized);
    }
    await _ref
        .read(settingsProvider.notifier)
        .addAdBlockAllowlistDomain(normalized);
    if (current.enabled) {
      try {
        await reloadRuntimeConfigIfConnected();
      } catch (e) {
        return _s.reloadFailed(e);
      }
    }
    return _s.adBlockDomainAllowed(normalized);
  }

  Future<String> removeAdBlockAllowlistDomain(String domain) async {
    final normalized =
        AdBlockConfig.normalizeDomain(domain) ?? domain.trim().toLowerCase();
    await _ref
        .read(settingsProvider.notifier)
        .removeAdBlockAllowlistDomain(normalized);
    if (_ref.read(settingsProvider).adBlock.enabled) {
      try {
        await reloadRuntimeConfigIfConnected();
      } catch (e) {
        return _s.reloadFailed(e);
      }
    }
    return _s.adBlockDomainRemoved(normalized);
  }

  /// Restarts the active VPN tunnel cleanly so network-level setting changes
  /// (TUN, LAN bypass, per-app proxy) take effect immediately.
  Future<String> reconnect() async {
    if (!state.isConnected) return _s.settingsSaved;
    await disconnect();
    await Future.delayed(const Duration(milliseconds: 300));
    return connect();
  }

  /// Toggles Windows System Proxy live on the running core without dropping connections.
  Future<bool> setSystemProxyLive(bool enabled) async {
    final bridge = _ref.read(vpnBridgeProvider);
    if (!state.isConnected || bridge is! WindowsVpnBridge) {
      return false;
    }
    return bridge.setSystemProxyLive(enabled: enabled, port: _activeMixedPort);
  }

  /// Cleanly stops the desktop core and restores system proxy before exiting.
  Future<void> shutdownForExit() async {
    if (state.isConnected || state.isConnecting) {
      await disconnect();
    } else {
      try {
        await _ref.read(vpnBridgeProvider).stopVpn();
      } catch (_) {}
    }
  }

  Future<String> updateGeoDatabases() async {
    if (!state.isConnected || _apiClient == null) {
      return _s.connectBeforeUpdateGeo;
    }
    try {
      await _apiClient!.updateGeoDatabases();
      return _s.geoUpdated;
    } catch (e) {
      return _s.geoUpdateFailed(e);
    }
  }

  Future<List<RuleProviderItem>> fetchRuleProviders() async {
    if (!state.isConnected || _apiClient == null) {
      return const [];
    }
    return _apiClient!.getRuleProviders();
  }

  Future<List<RoutingRuleItem>> fetchRules() async {
    if (!state.isConnected || _apiClient == null) {
      return const [];
    }
    return _apiClient!.getRules();
  }

  Future<String> refreshRuleProvider(String name) async {
    if (!state.isConnected || _apiClient == null) {
      return _s.connectBeforeUpdateProvider;
    }
    try {
      await _apiClient!.updateRuleProvider(name);
      return _s.providerUpdated(name);
    } catch (e) {
      return _s.updateFailed(e);
    }
  }

  Future<void> _attachLiveMihomo(
    String controllerAddr,
    String secret, {
    required DateTime startedAt,
  }) async {
    _detachStreams();
    final client = MihomoApiClient(baseUrl: controllerAddr, secret: secret);
    _apiClient = client;
    _activeControllerAddress = controllerAddr;
    _activeControllerSecret = secret;

    String versionText = state.coreVersion;
    Map<String, ProxyNode> proxies = state.proxies;
    List<String> groupOrder = state.groupOrder;
    final activeProfileId = _ref.read(profilesProvider).activeProfileId;

    // Capture any selector choices or auto-group overrides the user made while disconnected
    final preConnectSelections = <String, String>{};
    for (final entry in state.proxies.entries) {
      final group = entry.value;
      if (group.groupType == ProxyGroupType.selector &&
          group.now != null &&
          group.now!.isNotEmpty) {
        preConnectSelections[entry.key] = group.now!;
      } else if ((group.groupType == ProxyGroupType.urlTest ||
              group.groupType == ProxyGroupType.fallback) &&
          group.fixed != null &&
          group.fixed!.isNotEmpty) {
        preConnectSelections[entry.key] = group.fixed!;
      }
    }

    try {
      final ver = await client.getVersion();
      versionText = 'mihomo ${ver.version}';
      var loaded = await client.getProxies();
      if (loaded.isNotEmpty) {
        // Prefer the original proxy-groups ordering from the active profile YAML
        final preferredOrder = await _readPreferredGroupOrder();
        final availableGroups = loaded.values
            .where(
              (e) => e.isGroup && !e.hidden && e.name.toUpperCase() != 'GLOBAL',
            )
            .map((e) => e.name)
            .toSet();
        groupOrder = [
          ...preferredOrder.where(availableGroups.contains),
          ...availableGroups.where((g) => !preferredOrder.contains(g)),
        ];

        final primaryGroup = _primaryGroupIn(groupOrder, loaded);
        final pending = _pendingNodeSelection;
        if (pending != null &&
            pending.profileId == activeProfileId &&
            primaryGroup != null) {
          final hops = _findSelectionPath(
            loaded,
            primaryGroup,
            pending.nodeName,
          );
          for (final hop in hops) {
            preConnectSelections[hop.group] = hop.member;
          }
        }

        // Apply pre-connect user selections onto the live mihomo core
        for (final sel in preConnectSelections.entries) {
          final liveGroup = loaded[sel.key];
          final supportsPreSelect =
              liveGroup != null &&
              (liveGroup.groupType == ProxyGroupType.selector ||
                  liveGroup.groupType == ProxyGroupType.urlTest ||
                  liveGroup.groupType == ProxyGroupType.fallback);
          if (supportsPreSelect &&
              liveGroup.all.contains(sel.value) &&
              liveGroup.now != sel.value) {
            try {
              await client.selectProxy(sel.key, sel.value);
            } catch (_) {}
          }
        }
        loaded = await client.getProxies();
        proxies = loaded;

        // If user is in Global mode and GLOBAL is still on DIRECT, point it to the primary group
        if (_ref.read(settingsProvider).mode == ProxyMode.global &&
            groupOrder.isNotEmpty &&
            loaded['GLOBAL']?.now == 'DIRECT') {
          try {
            await client.selectProxy('GLOBAL', groupOrder.first);
          } catch (_) {}
        }
      }
    } catch (_) {}

    final nextProfileNodes = Map<String, List<ProxyNode>>.from(
      state.profileNodes,
    );
    if (activeProfileId != null && proxies.isNotEmpty) {
      final existingList =
          nextProfileNodes[activeProfileId] ?? const <ProxyNode>[];
      final existingNames = <String>{};
      final merged = <ProxyNode>[];
      for (final node in existingList) {
        existingNames.add(node.name);
        final live = proxies[node.name];
        merged.add(
          live != null && live.history.isNotEmpty
              ? node.copyWith(history: live.history)
              : node,
        );
      }
      for (final live in proxies.values) {
        if (isRealLeafNode(live) && existingNames.add(live.name)) {
          merged.add(live);
        }
      }
      nextProfileNodes[activeProfileId] = merged;
    }

    final primaryGroup = _primaryGroupIn(groupOrder, proxies);
    final resolved = primaryGroup != null
        ? ResolvedOutbound.resolve(proxies, primaryGroup)
        : null;
    final resolvedNode = resolved != null ? proxies[resolved.nodeName] : null;
    String? nextSelectedNode;
    if (resolvedNode != null && isRealLeafNode(resolvedNode)) {
      nextSelectedNode = resolvedNode.name;
    } else if (_pendingNodeSelection?.profileId == activeProfileId) {
      nextSelectedNode = _pendingNodeSelection!.nodeName;
    } else {
      nextSelectedNode = state.selectedNodeName;
    }
    _pendingNodeSelection = null;

    state = state.copyWith(
      vpnStatus: VpnStatus.connected,
      coreVersion: versionText,
      startedAt: startedAt,
      elapsed: DateTime.now().difference(startedAt),
      proxies: proxies,
      groupOrder: groupOrder,
      profileNodes: nextProfileNodes,
      selectedNodeName: nextSelectedNode,
      clearSelectedNode: nextSelectedNode == null,
      activeGroupName: groupOrder.contains(state.activeGroupName)
          ? state.activeGroupName
          : (groupOrder.isNotEmpty ? groupOrder.first : null),
    );

    // Immediately probe the active outbound node so Dashboard shows real latency right away
    final activeOutbound = state.primaryOutbound;
    if (activeOutbound != null && activeOutbound.nodeName != 'DIRECT') {
      unawaited(testSingleNodeDelay(activeOutbound.nodeName));
    }

    _ref.read(pomeloTelemetryProvider.notifier).state = PomeloTelemetryState(
      elapsed: DateTime.now().difference(startedAt),
    );
    if (_isForegroundActive) {
      _startLiveTrafficAndTimer();
      if (_inspectorListeners > 0) {
        _startInspectorStreams();
      } else if (_shouldWatchConnections) {
        _startConnectionsStream();
      }
    }
  }

  void _startLiveTrafficAndTimer() {
    final client = _apiClient;
    if (client == null || !state.isConnected) return;

    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isConnected) return;
      final started = state.startedAt ?? DateTime.now();
      final telemetryNotifier = _ref.read(pomeloTelemetryProvider.notifier);
      telemetryNotifier.state = telemetryNotifier.state.copyWith(
        elapsed: DateTime.now().difference(started),
      );
    });

    _trafficSub ??= client.watchTraffic().listen((sample) {
      final telemetryNotifier = _ref.read(pomeloTelemetryProvider.notifier);
      final prev = telemetryNotifier.state;
      final nextDown = [
        ...prev.downHistory.skip(1),
        sample.downBytesPerSec.toDouble(),
      ];
      final nextUp = [
        ...prev.upHistory.skip(1),
        sample.upBytesPerSec.toDouble(),
      ];
      telemetryNotifier.state = prev.copyWith(
        downBytesPerSec: sample.downBytesPerSec,
        upBytesPerSec: sample.upBytesPerSec,
        downTotalBytes: _connSub == null
            ? prev.downTotalBytes + sample.downBytesPerSec
            : prev.downTotalBytes,
        upTotalBytes: _connSub == null
            ? prev.upTotalBytes + sample.upBytesPerSec
            : prev.upTotalBytes,
        downHistory: nextDown,
        upHistory: nextUp,
      );
    }, onError: (_) {});
  }

  void _startConnectionsStream() {
    final client = _apiClient;
    if (client == null || !state.isConnected) return;

    _connSub ??= client.watchConnections().listen((snapshot) {
      final telemetryNotifier = _ref.read(pomeloTelemetryProvider.notifier);
      telemetryNotifier.state = telemetryNotifier.state.copyWith(
        downTotalBytes: snapshot.downloadTotal,
        upTotalBytes: snapshot.uploadTotal,
      );
      _ref.read(pomeloConnectionsProvider.notifier).state =
          snapshot.connections;
      recordConnectionsForAdBlock(snapshot.connections);
    }, onError: (_) {});
  }

  void _startInspectorStreams() {
    final client = _apiClient;
    if (client == null || !state.isConnected) return;

    _startConnectionsStream();

    _logSub ??= client.watchLogs().listen((entry) {
      final logsNotifier = _ref.read(pomeloLogsProvider.notifier);
      final updated = [entry, ...logsNotifier.state];
      if (updated.length > 200) updated.removeRange(200, updated.length);
      logsNotifier.state = updated;
    }, onError: (_) {});
  }

  void _pauseLiveStreams() {
    _tickTimer?.cancel();
    _tickTimer = null;
    _trafficSub?.cancel();
    _trafficSub = null;
    _connSub?.cancel();
    _connSub = null;
    _logSub?.cancel();
    _logSub = null;
  }

  Future<String> setProxyMode(ProxyMode mode) async {
    await _ref.read(settingsProvider.notifier).setMode(mode);
    if (state.isConnected && _apiClient != null) {
      try {
        await _apiClient!.setMode(mode);
        if (mode == ProxyMode.global) {
          final primary = state.primaryGroupName;
          final globalNow = state.proxies['GLOBAL']?.now;
          if (primary != null && (globalNow == null || globalNow == 'DIRECT')) {
            await _apiClient!.selectProxy('GLOBAL', primary);
          }
        }
        if (_ref.read(settingsProvider).closeConnectionsOnSwitch) {
          await _apiClient!.closeAllConnections();
        }
      } catch (_) {}
    }
    return _s.modeSwitched(mode.modeLabel(_s.isEn));
  }

  void selectGroup(String groupName) {
    state = state.copyWith(activeGroupName: groupName);
  }

  List<({String group, String member})> _findSelectionPath(
    Map<String, ProxyNode> proxies,
    String startGroup,
    String targetNode,
  ) {
    final visited = <String>{startGroup};
    final queue =
        <({String group, List<({String group, String member})> hops})>[
          (group: startGroup, hops: const []),
        ];

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      final group = proxies[current.group];
      if (group == null || !group.isGroup) continue;
      if (group.all.contains(targetNode)) {
        return [
          (group: current.group, member: targetNode),
          ...current.hops.reversed,
        ];
      }
      for (final member in group.all) {
        final memberNode = proxies[member];
        if (memberNode != null && memberNode.isGroup && visited.add(member)) {
          queue.add((
            group: member,
            hops: [...current.hops, (group: current.group, member: member)],
          ));
        }
      }
    }
    return const [];
  }

  /// Selects a leaf node inside [profileId] (Shadowrocket-style).
  /// Switches the active profile automatically if clicking a node from another profile.
  Future<String> selectSubscriptionNode(
    String profileId,
    String nodeName,
  ) async {
    final profilesState = _ref.read(profilesProvider);
    final targetProfile = profilesState.profiles
        .where((p) => p.id == profileId)
        .firstOrNull;
    if (targetProfile == null) return _s.noAvailableProfile;

    final currentActiveId = profilesState.activeProfileId;

    if (profileId == currentActiveId) {
      final updatedProxies = Map<String, ProxyNode>.from(state.proxies);
      final primaryName = state.primaryGroupName;
      if (primaryName != null) {
        final hops = _findSelectionPath(updatedProxies, primaryName, nodeName);
        for (final hop in hops) {
          final group = updatedProxies[hop.group];
          if (group == null) continue;
          final isAuto =
              group.groupType == ProxyGroupType.urlTest ||
              group.groupType == ProxyGroupType.fallback;
          if (state.isConnected && _apiClient != null) {
            await _apiClient!.selectProxy(hop.group, hop.member);
          }
          updatedProxies[hop.group] = group.copyWith(
            now: hop.member,
            fixed: isAuto ? hop.member : group.fixed,
          );
        }
        if (state.isConnected &&
            _apiClient != null &&
            hops.isNotEmpty &&
            _ref.read(settingsProvider).closeConnectionsOnSwitch) {
          try {
            await _apiClient!.closeAllConnections();
          } catch (_) {}
        }
      }

      state = state.copyWith(
        proxies: updatedProxies,
        selectedNodeName: nodeName,
      );

      if (state.isConnected) {
        final liveDelay = state.proxies[nodeName]?.latestDelay;
        if (liveDelay == null) {
          unawaited(testSingleNodeDelay(nodeName));
        }
      }
      return _s.selectedNodeToast(nodeName);
    }

    _pendingNodeSelection = (profileId: profileId, nodeName: nodeName);
    await _ref.read(profilesProvider.notifier).activate(profileId);

    try {
      final preview = await _readParsedPreviewFromFile(targetProfile.filePath);
      if (preview != null) {
        final updatedProxies = Map<String, ProxyNode>.from(preview.proxies);
        final primaryName = _primaryGroupIn(preview.groupOrder, updatedProxies);
        if (primaryName != null) {
          final hops = _findSelectionPath(
            updatedProxies,
            primaryName,
            nodeName,
          );
          for (final hop in hops) {
            final group = updatedProxies[hop.group];
            if (group != null) {
              final isAuto =
                  group.groupType == ProxyGroupType.urlTest ||
                  group.groupType == ProxyGroupType.fallback;
              updatedProxies[hop.group] = group.copyWith(
                now: hop.member,
                fixed: isAuto ? hop.member : group.fixed,
              );
            }
          }
        }
        state = state.copyWith(
          proxies: updatedProxies,
          groupOrder: preview.groupOrder,
          activeGroupName: primaryName,
          selectedNodeName: nodeName,
        );
      }
    } catch (_) {}

    if (state.isConnected) {
      await reconnect();
    } else {
      _pendingNodeSelection = null;
    }

    return _s.switchedProfileNode(targetProfile.name, nodeName);
  }

  Future<String> selectNode(String groupName, String nodeName) async {
    final group = state.proxies[groupName];
    if (group == null) return _s.groupNotFound;

    final updatedProxies = Map<String, ProxyNode>.from(state.proxies);
    final isAutoGroup =
        group.groupType == ProxyGroupType.urlTest ||
        group.groupType == ProxyGroupType.fallback;

    if (state.isConnected && _apiClient != null) {
      await _apiClient!.selectProxy(groupName, nodeName);
    }
    updatedProxies[groupName] = group.copyWith(
      now: nodeName,
      fixed: isAutoGroup ? nodeName : group.fixed,
    );

    final primaryName = state.primaryGroupName;
    if (primaryName != null && primaryName != groupName) {
      final primaryGroup = updatedProxies[primaryName];
      if (primaryGroup != null &&
          primaryGroup.groupType == ProxyGroupType.selector &&
          primaryGroup.all.contains(groupName) &&
          primaryGroup.now != groupName) {
        if (state.isConnected && _apiClient != null) {
          await _apiClient!.selectProxy(primaryName, groupName);
        }
        updatedProxies[primaryName] = primaryGroup.copyWith(now: groupName);
      }
    }

    if (state.isConnected &&
        _apiClient != null &&
        _ref.read(settingsProvider).closeConnectionsOnSwitch) {
      try {
        await _apiClient!.closeAllConnections();
      } catch (_) {}
    }

    state = state.copyWith(proxies: updatedProxies, activeGroupName: groupName);

    // If connected and the newly resolved outbound has no latency yet, probe it automatically
    if (state.isConnected) {
      final resolved = state.primaryOutbound;
      if (resolved != null &&
          resolved.delay == null &&
          resolved.nodeName != 'DIRECT' &&
          resolved.nodeName != 'REJECT') {
        unawaited(testSingleNodeDelay(resolved.nodeName));
      }
    }

    final displayGroup = _s.localizeGroupName(groupName);
    final displayNode = (state.proxies[nodeName]?.isGroup ?? false)
        ? _s.localizeGroupName(nodeName)
        : nodeName;
    return isAutoGroup
        ? _s.nodeFixed(displayGroup, displayNode)
        : _s.nodeSelected(displayGroup, displayNode);
  }

  Future<String> unfixGroup(String groupName) async {
    final group = state.proxies[groupName];
    if (group == null) return _s.groupNotFound;

    if (state.isConnected && _apiClient != null) {
      try {
        await _apiClient!.unfixProxy(groupName);
        final refreshed = await _apiClient!.getProxies();
        if (refreshed.isNotEmpty) {
          state = state.copyWith(proxies: refreshed);
        }
      } catch (e) {
        return _s.unfixFailed(e);
      }
    } else {
      final updated = Map<String, ProxyNode>.from(state.proxies);
      updated[groupName] = ProxyNode(
        name: group.name,
        type: group.type,
        udp: group.udp,
        now: group.now,
        all: group.all,
        history: group.history,
        hidden: group.hidden,
        icon: group.icon,
        fixed: null,
      );
      state = state.copyWith(proxies: updated);
    }
    return _s.groupUnfixed(_s.localizeGroupName(groupName));
  }

  static const _udpOnlyProtocols = {
    'hysteria2',
    'hy2',
    'hysteria',
    'tuic',
    'wireguard',
  };

  Future<Map<String, ({String server, int port, String type})>>
  _loadOfflineEndpoints() async {
    final profile = _ref.read(profilesProvider).activeProfile;
    if (profile == null) return const {};
    return _loadEndpointsForProfile(profile);
  }

  Future<int> _measureTcpDelay(
    String host,
    int port, {
    bool isUdpOnlyProtocol = false,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 5),
      );
      sw.stop();
      socket.destroy();
      return sw.elapsedMilliseconds.clamp(1, 99999);
    } on SocketException catch (e) {
      sw.stop();
      // QUIC / UDP-only servers often reply with TCP RST (ECONNREFUSED) when probed over TCP,
      // which still reflects one network RTT to the host.
      final code = e.osError?.errorCode;
      if (isUdpOnlyProtocol &&
          (code == 61 || code == 111) &&
          sw.elapsedMilliseconds < 4500) {
        return sw.elapsedMilliseconds.clamp(1, 99999);
      }
      return -1;
    } catch (_) {
      return -1;
    }
  }

  Future<int> _measureOfflineNodeDelay(
    String nodeName,
    Map<String, ({String server, int port, String type})> fallbackEndpoints, {
    Set<String>? visited,
  }) async {
    final seen = visited ?? <String>{};
    if (!seen.add(nodeName)) return -1;
    if (nodeName == 'REJECT') return -1;

    if (nodeName == 'DIRECT') {
      final uri = Uri.tryParse(_ref.read(settingsProvider).delayTestUrl);
      final host = (uri != null && uri.host.isNotEmpty)
          ? uri.host
          : 'www.gstatic.com';
      final port = (uri != null && uri.hasPort)
          ? uri.port
          : (uri?.scheme == 'https' ? 443 : 80);
      return _measureTcpDelay(host, port);
    }

    final node = state.proxies[nodeName];
    if (node?.isGroup == true) {
      final resolved = ResolvedOutbound.resolve(state.proxies, nodeName);
      if (resolved != null && resolved.nodeName != nodeName) {
        return _measureOfflineNodeDelay(
          resolved.nodeName,
          fallbackEndpoints,
          visited: seen,
        );
      }
      return -1;
    }

    final fallback = fallbackEndpoints[nodeName];
    final server = (node?.server != null && node!.server!.isNotEmpty)
        ? node.server
        : fallback?.server;
    final port = (node?.port != null && node!.port! > 0)
        ? node.port
        : fallback?.port;
    final type = node?.type ?? fallback?.type ?? '';
    if (server == null || server.isEmpty || port == null || port <= 0) {
      return -1;
    }

    return _measureTcpDelay(
      server,
      port,
      isUdpOnlyProtocol: _udpOnlyProtocols.contains(type.toLowerCase()),
    );
  }

  Future<Map<String, int>> _measureOfflineBatch(
    Iterable<String> leafNames,
    Map<String, ({String server, int port, String type})> fallbackEndpoints,
  ) async {
    final list = leafNames.toList();
    final results = <String, int>{};
    const batchSize = 8;
    for (var i = 0; i < list.length; i += batchSize) {
      final end = (i + batchSize < list.length) ? i + batchSize : list.length;
      final batch = list.sublist(i, end);
      final entries = await Future.wait(
        batch.map(
          (name) async => MapEntry(
            name,
            await _measureOfflineNodeDelay(name, fallbackEndpoints),
          ),
        ),
      );
      for (final entry in entries) {
        results[entry.key] = entry.value;
      }
    }
    return results;
  }

  void _applyOfflineDelays(
    Map<String, ProxyNode> updated,
    Iterable<String> leafTargets,
    Iterable<String> groupTargets,
    Map<String, int> leafDelays,
    DateTime now,
  ) {
    for (final name in leafTargets) {
      final existing = updated[name];
      if (existing != null) {
        updated[name] = existing.copyWith(
          history: [
            ProxyHistoryEntry(time: now, delay: leafDelays[name] ?? -1),
          ],
        );
      }
    }
    for (final groupName in groupTargets) {
      final existing = updated[groupName];
      if (existing == null) continue;
      int? delay = ResolvedOutbound.resolve(updated, groupName)?.delay;
      if (delay == null || delay < 0) {
        final positiveDelays = existing.all
            .map((m) => updated[m]?.latestDelay)
            .whereType<int>()
            .where((d) => d > 0)
            .toList();
        if (positiveDelays.isNotEmpty) {
          positiveDelays.sort();
          delay = positiveDelays.first;
        }
      }
      updated[groupName] = existing.copyWith(
        history: [ProxyHistoryEntry(time: now, delay: delay ?? -1)],
      );
    }
  }

  Future<String> testSingleNodeDelay(String nodeName) async {
    final existing = state.proxies[nodeName];
    if (existing == null) return _s.nodeNotFound;

    state = state.copyWith(testingNodes: {...state.testingNodes, nodeName});

    try {
      final int delayMs;
      if (state.isConnected && _apiClient != null) {
        final url = _ref.read(settingsProvider).delayTestUrl;
        delayMs = await _apiClient!.testProxyDelay(nodeName, url: url);
      } else {
        final needsFallback =
            existing.isGroup ||
            existing.server == null ||
            existing.server!.isEmpty ||
            existing.port == null ||
            existing.port! <= 0;
        final fallback = needsFallback
            ? await _loadOfflineEndpoints()
            : const <String, ({String server, int port, String type})>{};
        delayMs = await _measureOfflineNodeDelay(nodeName, fallback);
      }

      final updated = Map<String, ProxyNode>.from(state.proxies);
      final current = updated[nodeName] ?? existing;
      updated[nodeName] = current.copyWith(
        history: [ProxyHistoryEntry(time: DateTime.now(), delay: delayMs)],
      );
      final remaining = Set<String>.from(state.testingNodes)..remove(nodeName);
      state = state.copyWith(proxies: updated, testingNodes: remaining);
      return delayMs > 0
          ? _s.nodeDelayResult(nodeName, delayMs)
          : _s.nodeDelayTimeout(nodeName);
    } catch (e) {
      final remaining = Set<String>.from(state.testingNodes)..remove(nodeName);
      state = state.copyWith(testingNodes: remaining);
      return _s.testFailed(e);
    }
  }

  Future<String> testAllNodesLatency() async {
    if (state.groupOrder.isEmpty) return _s.noTestableGroup;

    final allTargets = <String>{};
    for (final groupName in state.groupOrder) {
      final group = state.proxies[groupName];
      if (group != null) {
        allTargets.addAll(group.all);
      }
    }
    if (allTargets.isEmpty) return _s.noTestableGroup;

    state = state.copyWith(testingNodes: allTargets);

    try {
      final now = DateTime.now();
      final updated = Map<String, ProxyNode>.from(state.proxies);

      if (state.isConnected && _apiClient != null) {
        final url = _ref.read(settingsProvider).delayTestUrl;
        final testedDelays = <String, int>{};
        for (final groupName in state.groupOrder) {
          final group = state.proxies[groupName];
          if (group == null || group.all.isEmpty) continue;
          if (group.all.every(testedDelays.containsKey)) continue;
          final delays = await _apiClient!.testGroupDelay(groupName, url: url);
          testedDelays.addAll(delays);
        }
        for (final name in allTargets) {
          final existing = updated[name];
          if (existing != null) {
            final ms = testedDelays[name] ?? -1;
            updated[name] = existing.copyWith(
              history: [ProxyHistoryEntry(time: now, delay: ms)],
            );
          }
        }
        state = state.copyWith(proxies: updated, testingNodes: const {});
        final reachableCount = testedDelays.values.where((d) => d > 0).length;
        return _s.groupTestDone(reachableCount);
      }

      final fallbackEndpoints = await _loadOfflineEndpoints();
      final leafTargets = <String>[];
      final groupTargets = <String>[];
      for (final name in allTargets) {
        if (state.proxies[name]?.isGroup == true) {
          groupTargets.add(name);
        } else {
          leafTargets.add(name);
        }
      }

      final leafDelays = await _measureOfflineBatch(
        leafTargets,
        fallbackEndpoints,
      );
      _applyOfflineDelays(updated, leafTargets, groupTargets, leafDelays, now);
      state = state.copyWith(proxies: updated, testingNodes: const {});
      final reachableCount = leafDelays.values.where((d) => d > 0).length;
      return _s.groupTestDone(reachableCount);
    } catch (e) {
      state = state.copyWith(testingNodes: const {});
      return _s.testFailed(e);
    }
  }

  Future<String> testAllProfilesConnectivity() {
    return _testProfilesSubset(_ref.read(profilesProvider).profiles);
  }

  Future<String> testProfileConnectivity(String profileId) {
    final target = _ref
        .read(profilesProvider)
        .profiles
        .where((p) => p.id == profileId)
        .toList();
    return _testProfilesSubset(target);
  }

  Future<String> _testProfilesSubset(List<Profile> profiles) async {
    final profilesState = _ref.read(profilesProvider);
    if (profiles.isEmpty) return _s.noTestableGroup;

    if (state.profileNodes.isEmpty) {
      await _syncAllProfileNodes(profilesState.profiles);
    }

    final activeProfileId = profilesState.activeProfileId;
    final nodesByProfile = <String, List<ProxyNode>>{};
    final allTestingKeys = <String>{};

    for (final profile in profiles) {
      var list = state.profileNodes[profile.id] ?? const <ProxyNode>[];
      if (profile.id == activeProfileId && list.isEmpty) {
        list = state.proxies.values.where(isRealLeafNode).toList();
      }
      nodesByProfile[profile.id] = list;
      for (final node in list) {
        allTestingKeys.add('${profile.id}::${node.name}');
      }
    }

    if (allTestingKeys.isEmpty) return _s.noTestableGroup;
    state = state.copyWith(testingNodes: allTestingKeys);

    try {
      final now = DateTime.now();
      final nextProfileNodes = Map<String, List<ProxyNode>>.from(
        state.profileNodes,
      );
      final nextProxies = Map<String, ProxyNode>.from(state.proxies);
      var reachableCount = 0;

      // 1. When connected, probe active profile via Mihomo core across its groups.
      final activeLiveDelays = <String, int>{};
      if (activeProfileId != null &&
          state.isConnected &&
          _apiClient != null &&
          state.groupOrder.isNotEmpty) {
        final url = _ref.read(settingsProvider).delayTestUrl;
        for (final groupName in state.groupOrder) {
          final group = state.proxies[groupName];
          if (group == null || group.all.isEmpty) continue;
          if (group.all.every(activeLiveDelays.containsKey)) continue;
          final delays = await _apiClient!.testGroupDelay(groupName, url: url);
          activeLiveDelays.addAll(delays);
        }
        for (final entry in activeLiveDelays.entries) {
          final existing = nextProxies[entry.key];
          if (existing != null) {
            nextProxies[entry.key] = existing.copyWith(
              history: [ProxyHistoryEntry(time: now, delay: entry.value)],
            );
          }
        }
      }

      // 2. Measure every profile's real leaf nodes (using live core for active profile when connected,
      //    and concurrent TCP handshake probes for disconnected / inactive profiles).
      for (final profile in profiles) {
        final nodes = nodesByProfile[profile.id] ?? const <ProxyNode>[];
        if (nodes.isEmpty) continue;

        final useLive =
            profile.id == activeProfileId &&
            state.isConnected &&
            _apiClient != null;

        final delays = <String, int>{};
        if (useLive) {
          for (final node in nodes) {
            delays[node.name] = activeLiveDelays[node.name] ?? -1;
          }
        } else {
          final endpoints = await _loadEndpointsForProfile(profile);
          const batchSize = 8;
          for (var i = 0; i < nodes.length; i += batchSize) {
            final end = (i + batchSize < nodes.length)
                ? i + batchSize
                : nodes.length;
            final batch = nodes.sublist(i, end);
            final measured = await Future.wait(
              batch.map((node) async {
                final ep = endpoints[node.name];
                final server = (node.server != null && node.server!.isNotEmpty)
                    ? node.server
                    : ep?.server;
                final port = (node.port != null && node.port! > 0)
                    ? node.port
                    : ep?.port;
                final type = ep?.type ?? node.type;
                if (server == null ||
                    server.isEmpty ||
                    port == null ||
                    port <= 0) {
                  return MapEntry(node.name, -1);
                }
                final ms = await _measureTcpDelay(
                  server,
                  port,
                  isUdpOnlyProtocol: _udpOnlyProtocols.contains(
                    type.toLowerCase(),
                  ),
                );
                return MapEntry(node.name, ms);
              }),
            );
            for (final item in measured) {
              delays[item.key] = item.value;
            }
          }
        }

        final updatedList = nodes.map((node) {
          final ms = delays[node.name] ?? -1;
          if (ms > 0) reachableCount++;
          if (profile.id == activeProfileId && nextProxies[node.name] != null) {
            nextProxies[node.name] = nextProxies[node.name]!.copyWith(
              history: [ProxyHistoryEntry(time: now, delay: ms)],
            );
          }
          return node.copyWith(
            history: [ProxyHistoryEntry(time: now, delay: ms)],
          );
        }).toList();
        nextProfileNodes[profile.id] = updatedList;
      }

      state = state.copyWith(
        proxies: nextProxies,
        profileNodes: nextProfileNodes,
        testingNodes: const {},
      );
      return _s.groupTestDone(reachableCount);
    } catch (e) {
      state = state.copyWith(testingNodes: const {});
      return _s.testFailed(e);
    }
  }

  Future<Map<String, ({String server, int port, String type})>>
  _loadEndpointsForProfile(Profile profile) async {
    try {
      final preview = await _readParsedPreviewFromFile(profile.filePath);
      if (preview == null) return const {};
      final map = <String, ({String server, int port, String type})>{};
      for (final entry in preview.proxies.entries) {
        final n = entry.value;
        if (n.server != null &&
            n.server!.isNotEmpty &&
            n.port != null &&
            n.port! > 0) {
          map[entry.key] = (server: n.server!, port: n.port!, type: n.type);
        }
      }
      return map;
    } catch (_) {
      return const {};
    }
  }

  Future<List<String>> _readPreferredGroupOrder() async {
    final profile = _ref.read(profilesProvider).activeProfile;
    if (profile == null) return const [];
    final preview = await _readParsedPreviewFromFile(profile.filePath);
    return preview?.groupOrder ?? const [];
  }

  Future<String> reloadActiveProfile() async {
    final profile = _ref.read(profilesProvider).activeProfile;
    if (profile == null) return _s.noAvailableProfile;

    if (!state.isConnected || _apiClient == null) {
      await _loadProxiesFromProfile(profile);
      return _s.switchedProfile(profile.name);
    }

    try {
      // Reconnect cleanly so Android VpnService re-establishes the TUN fd
      // and picks a conflict-free mixed-port for the reloaded profile.
      final result = await reconnect();
      if (state.isConnected) {
        return _s.reloadedProfile(profile.name);
      }
      return result;
    } catch (e) {
      return _s.reloadFailed(e);
    }
  }

  void clearLogs() {
    _ref.read(pomeloLogsProvider.notifier).state = const [];
  }

  Future<String> testGroupLatency(String groupName) async {
    final group = state.proxies[groupName];
    if (group == null) return _s.noTestableGroup;

    state = state.copyWith(testingNodes: group.all.toSet());

    try {
      final now = DateTime.now();
      final updated = Map<String, ProxyNode>.from(state.proxies);

      if (state.isConnected && _apiClient != null) {
        final url = _ref.read(settingsProvider).delayTestUrl;
        final delays = await _apiClient!.testGroupDelay(groupName, url: url);
        for (final nodeName in group.all) {
          final existing = updated[nodeName];
          if (existing != null) {
            final ms = delays[nodeName] ?? -1;
            updated[nodeName] = existing.copyWith(
              history: [ProxyHistoryEntry(time: now, delay: ms)],
            );
          }
        }
        state = state.copyWith(proxies: updated, testingNodes: const {});
        return _s.groupTestDone(delays.length);
      }

      final fallbackEndpoints = await _loadOfflineEndpoints();
      final leafTargets = <String>[];
      final groupTargets = <String>[];
      for (final name in group.all) {
        if (state.proxies[name]?.isGroup == true) {
          groupTargets.add(name);
        } else {
          leafTargets.add(name);
        }
      }
      final leafDelays = await _measureOfflineBatch(
        leafTargets,
        fallbackEndpoints,
      );
      _applyOfflineDelays(updated, leafTargets, groupTargets, leafDelays, now);
      state = state.copyWith(proxies: updated, testingNodes: const {});
      return _s.groupTestDone(leafDelays.values.where((d) => d > 0).length);
    } catch (e) {
      state = state.copyWith(testingNodes: const {});
      return _s.testFailed(e);
    }
  }

  Future<String> checkConnectivity() async {
    final outbound = state.primaryOutbound;
    final url = _ref.read(settingsProvider).delayTestUrl;
    if (!state.isConnected || _apiClient == null || outbound == null) {
      return _s.connectBeforeCheck;
    }
    final ms = await _apiClient!.testProxyDelay(outbound.nodeName, url: url);
    return ms > 0 ? _s.checkOk(ms) : _s.checkTimeout;
  }

  Future<String> closeConnection(String id) async {
    if (state.isConnected && _apiClient != null) {
      await _apiClient!.closeConnection(id);
    }
    final connsNotifier = _ref.read(pomeloConnectionsProvider.notifier);
    connsNotifier.state = connsNotifier.state.where((c) => c.id != id).toList();
    return _s.connectionClosed;
  }

  Future<String> closeAllConnections() async {
    if (state.isConnected && _apiClient != null) {
      await _apiClient!.closeAllConnections();
    }
    _ref.read(pomeloConnectionsProvider.notifier).state = const [];
    return _s.allConnectionsClosed;
  }

  void _detachStreams() {
    _pauseLiveStreams();
    _apiClient?.close();
    _apiClient = null;
    _activeControllerAddress = null;
    _activeControllerSecret = null;
  }

  @override
  void dispose() {
    _vpnStateSub?.cancel();
    _detachStreams();
    super.dispose();
  }
}

final pomeloControllerProvider =
    StateNotifierProvider<PomeloController, PomeloRuntimeState>((ref) {
      return PomeloController(ref);
    });
