import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/vpn_models.dart';
import 'desktop_bridge.dart';
import 'vpn_bridge.dart';

/// Windows desktop implementation of [VpnBridge] backed by `pomelo-core.exe`
/// (Go mihomo sidecar process) and [DesktopBridge] Win32 native channel.
class WindowsVpnBridge extends VpnBridge {
  WindowsVpnBridge({
    DesktopBridge? desktopBridge,
    String? coreExecutablePath,
  })  : _desktopBridge = desktopBridge ?? DesktopBridge(),
        _explicitCorePath = coreExecutablePath;

  final DesktopBridge _desktopBridge;
  final String? _explicitCorePath;

  final StreamController<VpnState> _stateController =
      StreamController<VpnState>.broadcast();
  VpnState _currentState = const VpnState();

  Process? _coreProcess;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  final List<String> _recentStderr = <String>[];
  bool _stopping = false;

  void _emitState(VpnState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  String? resolveCoreExecutablePath() {
    if (_explicitCorePath != null && _explicitCorePath.isNotEmpty) {
      final f = File(_explicitCorePath);
      if (f.existsSync()) return f.path;
      return null;
    }

    final exeDir = p.dirname(Platform.resolvedExecutable);
    final candidates = <String>[
      p.join(exeDir, 'pomelo-core.exe'),
      p.join(
        Directory.current.path,
        'windows',
        'runner',
        'resources',
        'core',
        'pomelo-core.exe',
      ),
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) {
        return candidate;
      }
    }
    return null;
  }

  bool _hasWintunDll(String corePath) {
    final besideCore = File(p.join(p.dirname(corePath), 'wintun.dll'));
    if (besideCore.existsSync()) return true;
    final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final system32Dll = File(p.join(sysRoot, 'System32', 'wintun.dll'));
    return system32Dll.existsSync();
  }

  Future<bool> isElevated() async {
    final fromNative = await _desktopBridge.isElevated();
    if (fromNative) return true;
    final corePath = resolveCoreExecutablePath();
    if (corePath == null) return false;
    try {
      final result = await Process.run(corePath, const ['is-admin']);
      if (result.exitCode != 0) return false;
      final decoded = jsonDecode(result.stdout.toString().trim());
      if (decoded is Map<String, dynamic>) {
        return decoded['isAdmin'] == true;
      }
    } catch (_) {}
    return false;
  }

  @override
  Future<bool> prepareVpnPermission() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<VpnState> getVpnState() async => _currentState;

  @override
  Stream<VpnState> watchVpnState() => _stateController.stream;

  @override
  Future<String?> validateConfig({
    required String configPath,
    required String homeDir,
  }) async {
    final corePath = resolveCoreExecutablePath();
    if (corePath == null) {
      return 'pomelo-core.exe not found; please build Windows core first.';
    }
    try {
      final res = await Process.run(corePath, [
        'validate',
        '--home',
        homeDir,
        '--config',
        configPath,
      ]);
      if (res.exitCode == 0) return null;
      final stderrText = res.stderr.toString().trim();
      if (stderrText.isNotEmpty) return stderrText;
      final stdoutText = res.stdout.toString().trim();
      return stdoutText.isNotEmpty
          ? stdoutText
          : 'Core validation failed (exit ${res.exitCode})';
    } catch (e) {
      return 'Failed to run core validator: $e';
    }
  }

  @override
  Future<VpnState> startVpn(VpnStartConfig config) async {
    await stopVpn();

    final corePath = resolveCoreExecutablePath();
    if (corePath == null) {
      const err = VpnState(
        status: VpnStatus.error,
        errorMessage: 'pomelo-core.exe not found next to application.',
      );
      _emitState(err);
      return err;
    }

    if (config.tunEnabled) {
      final admin = await isElevated();
      if (!admin) {
        const err = VpnState(
          status: VpnStatus.error,
          errorMessage: 'TUN mode requires Administrator privileges on Windows.',
        );
        _emitState(err);
        return err;
      }
      if (!_hasWintunDll(corePath)) {
        const err = VpnState(
          status: VpnStatus.error,
          errorMessage:
              'wintun.dll not found. Place wintun.dll next to pomelo.exe or disable TUN mode.',
        );
        _emitState(err);
        return err;
      }
    }

    _stopping = false;
    _recentStderr.clear();
    _emitState(const VpnState(status: VpnStatus.connecting));

    final args = <String>[
      'run',
      '--home',
      config.homeDir,
      '--config',
      config.configPath,
      '--controller',
      config.controllerAddress,
      '--secret',
      config.controllerSecret,
      '--watch-stdin',
      if (config.systemProxyEnabled) ...[
        '--sysproxy',
        '127.0.0.1:${config.mixedPort}',
      ],
    ];

    try {
      final process = await Process.start(
        corePath,
        args,
        workingDirectory: p.dirname(corePath),
      );
      _coreProcess = process;

      _stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        _recentStderr.add(trimmed);
        if (_recentStderr.length > 20) {
          _recentStderr.removeAt(0);
        }
      });

      _stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        _handleCoreStdoutLine(line, config);
      });

      unawaited(process.exitCode.then((code) {
        if (!identical(_coreProcess, process)) return;
        _coreProcess = null;
        if (_stopping || _currentState.status == VpnStatus.disconnected) {
          _emitState(const VpnState(status: VpnStatus.disconnected));
        } else if (_currentState.status != VpnStatus.error) {
          final detail = _recentStderr.isNotEmpty
              ? _recentStderr.last
              : 'pomelo-core exited unexpectedly (code $code)';
          _emitState(
            VpnState(status: VpnStatus.error, errorMessage: detail),
          );
        }
      }));

      return _currentState;
    } catch (e) {
      final err = VpnState(
        status: VpnStatus.error,
        errorMessage: 'Failed to start pomelo-core.exe: $e',
      );
      _emitState(err);
      return err;
    }
  }

  void _handleCoreStdoutLine(String line, VpnStartConfig config) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) return;
      final event = decoded['event']?.toString();
      switch (event) {
        case 'connected':
          _emitState(
            VpnState(
              status: VpnStatus.connected,
              startedAt: DateTime.now(),
              controllerAddress:
                  (decoded['controller'] as String?) ?? config.controllerAddress,
              controllerSecret: config.controllerSecret,
            ),
          );
          break;
        case 'error':
          _emitState(
            VpnState(
              status: VpnStatus.error,
              errorMessage:
                  decoded['message']?.toString() ?? 'Unknown core error',
            ),
          );
          break;
        case 'stopped':
          _emitState(const VpnState(status: VpnStatus.disconnected));
          break;
      }
    } catch (_) {
      // Ignore non-JSON log lines from mihomo dependencies
    }
  }

  /// Sends a live JSON command to toggle Windows System Proxy without restarting mihomo.
  Future<bool> setSystemProxyLive({
    required bool enabled,
    required int port,
  }) async {
    final process = _coreProcess;
    if (process == null) return false;
    try {
      final payload = jsonEncode({
        'cmd': 'sysproxy',
        'enable': enabled,
        'server': '127.0.0.1:$port',
      });
      process.stdin.writeln(payload);
      await process.stdin.flush();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stopVpn() async {
    final process = _coreProcess;
    _stopping = true;
    if (process != null) {
      try {
        process.stdin.writeln('{"cmd":"stop"}');
        await process.stdin.flush();
      } catch (_) {}

      try {
        await process.exitCode.timeout(const Duration(seconds: 3));
      } catch (_) {
        try {
          process.kill();
        } catch (_) {}
      }
      _coreProcess = null;
    }
    await _stdoutSub?.cancel();
    _stdoutSub = null;
    await _stderrSub?.cancel();
    _stderrSub = null;
    _emitState(const VpnState(status: VpnStatus.disconnected));
  }

  @override
  Future<List<InstalledApp>> getInstalledApps() async => const [];

  @override
  Future<String?> getSharedContainerDir() async => null;

  @override
  Future<String?> consumePendingDeepLink() =>
      _desktopBridge.consumePendingDeepLink();

  @override
  Future<String?> consumePendingShortcutAction() async => null;

  @override
  Future<({String versionName, int versionCode})?> getAppVersion() async {
    return await _desktopBridge.getAppVersion() ??
        (versionName: '1.1.10', versionCode: 21);
  }

  @override
  Future<Map<String, dynamic>> checkForAppUpdate() async =>
      const {'status': 'unavailable'};

  @override
  Future<bool> startFlexibleUpdate() async => false;

  @override
  Future<void> completeFlexibleUpdate() async {}

  @override
  Future<String?> getDeviceAbi() async => 'windows-x64';

  @override
  Future<bool> openExternalUrl(String url) async {
    final handled = await _desktopBridge.openExternalUrl(url);
    if (handled) return true;
    final uri = Uri.tryParse(url);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      return false;
    }
    try {
      await Process.start('cmd', ['/c', 'start', '', url], runInShell: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<({String name, String content})?> pickLocalYamlFile() =>
      _desktopBridge.pickLocalYamlFile();

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<bool> requestIgnoreBatteryOptimizations() async => true;
}
