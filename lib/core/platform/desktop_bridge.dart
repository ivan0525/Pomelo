import 'dart:ui';

import 'package:flutter/services.dart';

/// Platform bridge for Windows desktop native capabilities (`com.pomelo.pomelo/desktop`),
/// including tray state sync, launch-at-startup registry toggle, local YAML file dialog,
/// deep link handoff, and UAC elevation helpers.
class DesktopBridge {
  DesktopBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('com.pomelo.pomelo/desktop');

  final MethodChannel _channel;
  Future<void> Function(String action)? _trayActionHandler;
  Future<void> Function()? _quitRequestedHandler;
  void Function(String uri)? _deepLinkHandler;
  void Function(bool isMaximized)? _windowMaximizedHandler;

  void _syncHandler() {
    if (_trayActionHandler == null &&
        _quitRequestedHandler == null &&
        _deepLinkHandler == null &&
        _windowMaximizedHandler == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onTrayAction':
          final action = call.arguments as String?;
          if (action != null && action.isNotEmpty) {
            await _trayActionHandler?.call(action);
          }
          break;
        case 'onAppQuitRequested':
          await _quitRequestedHandler?.call();
          break;
        case 'onDeepLinkReceived':
          final uri = call.arguments as String?;
          if (uri != null && uri.isNotEmpty) {
            _deepLinkHandler?.call(uri);
          }
          break;
        case 'onWindowMaximizedChanged':
          final maximized = call.arguments as bool?;
          if (maximized != null) {
            _windowMaximizedHandler?.call(maximized);
          }
          break;
      }
    });
  }

  void setHandlers({
    Future<void> Function(String action)? onTrayAction,
    Future<void> Function()? onQuitRequested,
    void Function(String uri)? onDeepLinkReceived,
    void Function(bool isMaximized)? onWindowMaximizedChanged,
  }) {
    _trayActionHandler = onTrayAction;
    _quitRequestedHandler = onQuitRequested;
    _deepLinkHandler = onDeepLinkReceived;
    _windowMaximizedHandler = onWindowMaximizedChanged;
    _syncHandler();
  }

  Future<({String name, String content})?> pickLocalYamlFile() async {
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(
        'pickLocalYamlFile',
      );
      if (map == null) return null;
      final isEn = PlatformDispatcher.instance.locale.languageCode != 'zh';
      final name =
          (map['name'] as String?) ?? (isEn ? 'Local Profile' : '本地配置');
      final content = (map['content'] as String?) ?? '';
      return (name: name, content: content);
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> openExternalUrl(String url) async {
    try {
      final opened = await _channel.invokeMethod<bool>('openExternalUrl', {
        'url': url,
      });
      return opened == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<String?> consumePendingDeepLink() async {
    try {
      return await _channel.invokeMethod<String>('consumePendingDeepLink');
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> getLaunchAtStartup() async {
    try {
      final enabled = await _channel.invokeMethod<bool>('getLaunchAtStartup');
      return enabled == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> setLaunchAtStartup(bool enabled) async {
    try {
      final ok = await _channel.invokeMethod<bool>('setLaunchAtStartup', {
        'enabled': enabled,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> setMinimizeToTray(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setMinimizeToTray', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Ignore in widget tests without Win32 runner
    }
  }

  Future<void> updateTrayState({
    required bool connected,
    required String mode,
    required bool systemProxy,
    required String tooltip,
    required String showLabel,
    required String connectLabel,
    required String disconnectLabel,
    required String modeRuleLabel,
    required String modeGlobalLabel,
    required String modeDirectLabel,
    required String sysProxyLabel,
    required String quitLabel,
  }) async {
    try {
      await _channel.invokeMethod<void>('updateTrayState', {
        'connected': connected,
        'mode': mode,
        'systemProxy': systemProxy,
        'tooltip': tooltip,
        'showLabel': showLabel,
        'connectLabel': connectLabel,
        'disconnectLabel': disconnectLabel,
        'modeRuleLabel': modeRuleLabel,
        'modeGlobalLabel': modeGlobalLabel,
        'modeDirectLabel': modeDirectLabel,
        'sysProxyLabel': sysProxyLabel,
        'quitLabel': quitLabel,
      });
    } on MissingPluginException {
      // Ignore in widget tests without Win32 runner
    }
  }

  Future<bool> isElevated() async {
    try {
      final res = await _channel.invokeMethod<bool>('isElevated');
      return res == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> relaunchAsAdmin() async {
    try {
      final ok = await _channel.invokeMethod<bool>('relaunchAsAdmin');
      return ok == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> launchInstaller(
    String installerPath, {
    bool silent = true,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('launchInstaller', {
        'path': installerPath,
        'silent': silent,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> startWindowDrag() async {
    try {
      await _channel.invokeMethod<void>('startWindowDrag');
    } on MissingPluginException {
      // Ignore in widget tests without Win32 runner
    }
  }

  Future<void> minimizeWindow() async {
    try {
      await _channel.invokeMethod<void>('minimizeWindow');
    } on MissingPluginException {
      // Ignore in widget tests without Win32 runner
    }
  }

  Future<bool> toggleMaximizeWindow() async {
    try {
      final res = await _channel.invokeMethod<bool>('toggleMaximizeWindow');
      return res == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> closeWindow() async {
    try {
      await _channel.invokeMethod<void>('closeWindow');
    } on MissingPluginException {
      // Ignore in widget tests without Win32 runner
    }
  }

  Future<bool> isWindowMaximized() async {
    try {
      final res = await _channel.invokeMethod<bool>('isWindowMaximized');
      return res == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> setWindowTheme({required bool isDark}) async {
    try {
      await _channel.invokeMethod<void>('setWindowTheme', {'dark': isDark});
    } on MissingPluginException {
      // Ignore in widget tests without Win32 runner
    }
  }

  Future<void> quitApp() async {
    try {
      await _channel.invokeMethod<void>('quitApp');
    } on MissingPluginException {
      // Ignore in tests
    }
  }

  Future<({String versionName, int versionCode})?> getAppVersion() async {
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(
        'getAppVersion',
      );
      if (map == null) return null;
      final name = (map['versionName'] as String?) ?? '1.1.11';
      final code = (map['versionCode'] as num?)?.toInt() ?? 22;
      return (versionName: name, versionCode: code);
    } on MissingPluginException {
      return null;
    }
  }
}
