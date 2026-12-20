import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';

import '../models/vpn_models.dart';

/// Platform bridge communicating with Android VpnService and iOS NetworkExtension.
class VpnBridge {
  VpnBridge({
    MethodChannel? methodChannel,
    EventChannel? stateEventChannel,
  })  : _methodChannel =
            methodChannel ?? const MethodChannel('com.pomelo.pomelo/vpn'),
        _stateEventChannel = stateEventChannel ??
            const EventChannel('com.pomelo.pomelo/vpn_state');

  final MethodChannel _methodChannel;
  final EventChannel _stateEventChannel;
  void Function(String action)? _shortcutHandler;
  VoidCallback? _updateDownloadedHandler;

  void _syncMethodCallHandler() {
    if (_shortcutHandler == null && _updateDownloadedHandler == null) {
      _methodChannel.setMethodCallHandler(null);
      return;
    }
    _methodChannel.setMethodCallHandler((call) async {
      if (call.method == 'onShortcutAction') {
        final action = call.arguments as String?;
        if (action != null && action.isNotEmpty) {
          _shortcutHandler?.call(action);
        }
      } else if (call.method == 'onUpdateDownloaded') {
        _updateDownloadedHandler?.call();
      }
    });
  }

  /// Requests OS VPN permission (Android VpnService.prepare / iOS NETunnelProviderManager save).
  Future<bool> prepareVpnPermission() async {
    final granted = await _methodChannel.invokeMethod<bool>('prepareVpn');
    return granted == true;
  }

  /// Requests Android 13+ notification permission so the foreground VPN service
  /// notification and one-tap Disconnect action can remain visible.
  Future<bool> requestNotificationPermission() async {
    try {
      final granted = await _methodChannel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      return granted ?? true;
    } on MissingPluginException {
      return true;
    }
  }

  /// Starts the native VPN tunnel and mihomo core with the prepared runtime config.
  Future<VpnState> startVpn(VpnStartConfig config) async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'startVpn',
      config.toMap(),
    );
    if (result == null) {
      return const VpnState(status: VpnStatus.connecting);
    }
    return VpnState.fromMap(result);
  }

  /// Stops the native VPN tunnel and shuts down mihomo cleanly.
  Future<void> stopVpn() async {
    await _methodChannel.invokeMethod<void>('stopVpn');
  }

  /// Queries the current native VPN state (safe after app restart/reopen).
  Future<VpnState> getVpnState() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'getVpnState',
    );
    if (result == null) {
      return const VpnState();
    }
    return VpnState.fromMap(result);
  }

  /// Validates a YAML config file through the native mihomo core before applying.
  /// Returns null if valid, or the error string if invalid.
  Future<String?> validateConfig({
    required String configPath,
    required String homeDir,
  }) async {
    return _methodChannel.invokeMethod<String>('validateConfig', {
      'configPath': configPath,
      'homeDir': homeDir,
    });
  }

  /// Lists installed user/system apps (Android only; returns empty list on iOS).
  Future<List<InstalledApp>> getInstalledApps() async {
    final rawList = await _methodChannel.invokeListMethod<Object?>(
      'getInstalledApps',
    );
    if (rawList == null) return const [];
    return rawList
        .whereType<Map<Object?, Object?>>()
        .map(InstalledApp.fromMap)
        .toList();
  }

  /// Returns the shared container directory on iOS (App Group) or app files dir on Android.
  Future<String?> getSharedContainerDir() async {
    return _methodChannel.invokeMethod<String>('getSharedContainerDir');
  }

  /// Returns and consumes any pending clash:// or mihomo:// deep link URI.
  Future<String?> consumePendingDeepLink() async {
    return _methodChannel.invokeMethod<String>('consumePendingDeepLink');
  }

  /// Returns and consumes any pending app icon shortcut action (`toggle_vpn` / `scan_qr`).
  Future<String?> consumePendingShortcutAction() async {
    return _methodChannel.invokeMethod<String>('consumePendingShortcutAction');
  }

  /// Registers or clears the callback for launcher shortcut intents received while running.
  void setShortcutActionHandler(void Function(String action)? handler) {
    _shortcutHandler = handler;
    _syncMethodCallHandler();
  }

  /// Registers or clears the callback triggered when a flexible Play update finishes downloading.
  void setUpdateDownloadedHandler(VoidCallback? handler) {
    _updateDownloadedHandler = handler;
    _syncMethodCallHandler();
  }

  /// Queries the installed native app versionName and versionCode.
  Future<({String versionName, int versionCode})?> getAppVersion() async {
    final map = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'getAppVersion',
    );
    if (map == null) return null;
    final name = (map['versionName'] as String?) ?? '1.0.0';
    final code = (map['versionCode'] as num?)?.toInt() ?? 1;
    return (versionName: name, versionCode: code);
  }

  /// Checks Google Play Store for an available update via Play In-App Updates API.
  Future<Map<String, dynamic>> checkForAppUpdate() async {
    final map = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'checkForAppUpdate',
    );
    if (map == null) return const {'status': 'unavailable'};
    return map.map((key, value) => MapEntry('$key', value));
  }

  /// Launches Google Play's flexible update download flow.
  Future<bool> startFlexibleUpdate() async {
    final started = await _methodChannel.invokeMethod<bool>(
      'startFlexibleUpdate',
    );
    return started == true;
  }

  /// Completes a downloaded flexible update by restarting the app into the new version.
  Future<void> completeFlexibleUpdate() async {
    await _methodChannel.invokeMethod<void>('completeFlexibleUpdate');
  }

  /// Queries the device's primary Android ABI (e.g., `arm64-v8a` / `x86_64`).
  Future<String?> getDeviceAbi() async {
    return _methodChannel.invokeMethod<String>('getDeviceAbi');
  }

  /// Android only: whether the app is allowed to install unknown APKs (API 26+).
  Future<bool> canRequestPackageInstalls() async {
    try {
      final allowed = await _methodChannel.invokeMethod<bool>(
        'canRequestPackageInstalls',
      );
      return allowed == true;
    } on MissingPluginException {
      return false;
    }
  }

  /// Android only: launches the system package installer for a verified APK inside
  /// `cacheDir/pomelo-updates/`. Returns `'launched'`, `'permission_required'`, or `'error'`.
  Future<String> installApk(String filePath) async {
    try {
      final status = await _methodChannel.invokeMethod<String>(
        'installApk',
        {'path': filePath},
      );
      return status ?? 'error';
    } on MissingPluginException {
      return 'error';
    }
  }

  /// Opens an HTTP/HTTPS URL in the external system browser.
  Future<bool> openExternalUrl(String url) async {
    final opened = await _methodChannel.invokeMethod<bool>(
      'openExternalUrl',
      {'url': url},
    );
    return opened == true;
  }

  /// Opens the native document picker to select a local Clash YAML file.
  /// Returns `{name, content}` or null if cancelled.
  Future<({String name, String content})?> pickLocalYamlFile() async {
    final map = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'pickLocalYamlFile',
    );
    if (map == null) return null;
    final isEn = PlatformDispatcher.instance.locale.languageCode != 'zh';
    final name = (map['name'] as String?) ?? (isEn ? 'Local Profile' : '本地配置');
    final content = (map['content'] as String?) ?? '';
    return (name: name, content: content);
  }

  /// Android only: reports whether the app is exempt from battery optimizations.
  Future<bool> isIgnoringBatteryOptimizations() async {
    final result = await _methodChannel.invokeMethod<bool>(
      'isIgnoringBatteryOptimizations',
    );
    return result == true;
  }

  /// Android only: launches system prompt to whitelist the app from battery optimization.
  Future<bool> requestIgnoreBatteryOptimizations() async {
    final result = await _methodChannel.invokeMethod<bool>(
      'requestIgnoreBatteryOptimizations',
    );
    return result == true;
  }

  /// Broadcast stream of native VPN lifecycle updates.
  Stream<VpnState> watchVpnState() {
    return _stateEventChannel.receiveBroadcastStream().map((event) {
      if (event is Map<Object?, Object?>) {
        return VpnState.fromMap(event);
      }
      return const VpnState();
    });
  }
}
