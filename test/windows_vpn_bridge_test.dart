import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pomelo/core/config/config_generator.dart';
import 'package:pomelo/core/models/proxy_models.dart';
import 'package:pomelo/core/models/settings_models.dart';
import 'package:pomelo/core/platform/desktop_bridge.dart';
import 'package:pomelo/core/platform/windows_vpn_bridge.dart';
import 'package:pomelo/core/services/app_update_service.dart';
import 'package:pomelo/core/storage/pomelo_storage.dart';
import 'package:pomelo/l10n/app_strings.dart';
import 'package:pomelo/state/pomelo_providers.dart';
import 'package:pomelo/theme/pomelo_theme.dart';
import 'package:pomelo/widgets/windows_ota_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaml/yaml.dart';

const _sampleYaml = '''
proxies:
  - name: "HK-01"
    type: ss
    server: example.com
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "HK-01"
rules:
  - MATCH,Proxy
''';

void main() {
  group('Windows Desktop support', () {
    test('AppSettings serializes and restores desktop fields safely', () {
      const defaults = AppSettings();
      expect(defaults.systemProxyEnabled, isFalse);
      expect(defaults.launchAtStartup, isFalse);
      expect(defaults.minimizeToTray, isTrue);

      final custom = defaults.copyWith(
        systemProxyEnabled: true,
        launchAtStartup: true,
        minimizeToTray: false,
      );
      final restored = AppSettings.fromJson(custom.toJson());
      expect(restored.systemProxyEnabled, isTrue);
      expect(restored.launchAtStartup, isTrue);
      expect(restored.minimizeToTray, isFalse);

      // Legacy mobile JSON without desktop keys keeps safe defaults
      final legacy = AppSettings.fromJson(const {'theme': 'dark'});
      expect(legacy.systemProxyEnabled, isFalse);
      expect(legacy.launchAtStartup, isFalse);
      expect(legacy.minimizeToTray, isTrue);
    });

    test('PomeloStorage uses desktop defaults only when requested', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = PomeloStorage(prefs);

      final mobileDefaults = storage.loadSettings(desktopDefaults: false);
      expect(mobileDefaults.tunEnabled, isTrue);
      expect(mobileDefaults.systemProxyEnabled, isFalse);

      final desktopDefaults = storage.loadSettings(desktopDefaults: true);
      expect(desktopDefaults.tunEnabled, isFalse);
      expect(desktopDefaults.systemProxyEnabled, isTrue);
    });

    test(
      'ConfigGenerator generates desktop Wintun TUN config when desktopTunMode is true',
      () {
        const generator = ConfigGenerator();

        final tunOn = generator.generateRuntimeYaml(
          _sampleYaml,
          const RuntimeConfigOptions(
            controllerAddress: '127.0.0.1:24567',
            controllerSecret: 'sec',
            settings: AppSettings(
              mode: ProxyMode.rule,
              tunEnabled: true,
              ipv6Enabled: true,
            ),
            desktopTunMode: true,
          ),
        );
        final parsedOn = loadYaml(tunOn) as YamlMap;
        expect(parsedOn['tun']['enable'], isTrue);
        expect(parsedOn['tun']['stack'], 'mixed');
        expect(parsedOn['tun']['mtu'], 1500);
        expect(parsedOn['tun']['auto-route'], isTrue);
        expect(parsedOn['tun']['auto-detect-interface'], isTrue);
        expect(parsedOn['tun']['strict-route'], isTrue);
        expect(parsedOn['tun']['inet6-address'], ['fdfe:dcba:9876::1/126']);

        final tunOff = generator.generateRuntimeYaml(
          _sampleYaml,
          const RuntimeConfigOptions(
            controllerAddress: '127.0.0.1:24567',
            controllerSecret: 'sec',
            settings: AppSettings(tunEnabled: false),
            desktopTunMode: true,
          ),
        );
        final parsedOff = loadYaml(tunOff) as YamlMap;
        expect(parsedOff['tun']['enable'], isFalse);

        // Mobile path remains untouched
        final mobileYaml = generator.generateRuntimeYaml(
          _sampleYaml,
          const RuntimeConfigOptions(
            controllerAddress: '127.0.0.1:24567',
            controllerSecret: 'sec',
            settings: AppSettings(tunEnabled: true),
            tunFileDescriptor: 7,
            desktopTunMode: false,
          ),
        );
        final parsedMobile = loadYaml(mobileYaml) as YamlMap;
        expect(parsedMobile['tun']['stack'], 'gvisor');
        expect(parsedMobile['tun']['mtu'], 9000);
        expect(parsedMobile['tun']['auto-route'], isFalse);
        expect(parsedMobile['tun']['file-descriptor'], 7);
      },
    );

    test(
      'AppUpdateService.pickWindowsAssetUrl selects Windows setup installer and zip fallback',
      () {
        const assets = [
          {
            'name': 'Pomelo-v1.0.8-arm64-v8a.apk',
            'browser_download_url': 'https://example.com/app.apk',
          },
          {
            'name': 'Pomelo-v1.0.8-windows-x64.zip',
            'browser_download_url': 'https://example.com/win-x64.zip',
          },
          {
            'name': 'Pomelo-v1.0.8-windows-x64-setup.exe',
            'browser_download_url': 'https://example.com/win-x64-setup.exe',
          },
          {
            'name': 'Pomelo-v1.0.8-windows-arm64.zip',
            'browser_download_url': 'https://example.com/win-arm64.zip',
          },
        ];

        expect(
          AppUpdateService.pickWindowsAssetUrl(
            assets,
            preferredAbi: 'windows-x64',
          ),
          'https://example.com/win-x64-setup.exe',
        );
        expect(
          AppUpdateService.pickWindowsAssetUrl(
            assets,
            preferredAbi: 'windows-arm64',
          ),
          'https://example.com/win-arm64.zip',
        );
        expect(
          AppUpdateService.pickWindowsAssetUrl(const [
            {
              'name': 'Pomelo-v1.0.8-arm64-v8a.apk',
              'browser_download_url': 'https://example.com/app.apk',
            },
          ], preferredAbi: 'windows-x64'),
          isNull,
        );
      },
    );

    test(
      'DesktopBridge.launchInstaller invokes native channel with path and silent flag',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel('com.pomelo.pomelo/desktop');
        final calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call);
              return true;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final bridge = DesktopBridge(channel: channel);
        final ok = await bridge.launchInstaller(
          r'C:\Temp\Pomelo-v1.0.9-windows-x64-setup.exe',
          silent: true,
        );
        expect(ok, isTrue);
        expect(calls.length, 1);
        expect(calls.single.method, 'launchInstaller');
        expect(calls.single.arguments, {
          'path': r'C:\Temp\Pomelo-v1.0.9-windows-x64-setup.exe',
          'silent': true,
        });
      },
    );

    testWidgets(
      'WindowsOtaUpdateDialog renders version, size, notes, and actions',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final strings = AppStrings.resolve(
          AppLocalePreference.en,
          const Locale('en'),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: PomeloTheme.build(Brightness.light),
              home: Scaffold(
                body: WindowsOtaUpdateDialog(
                  release: const GithubReleaseUpdateResult(
                    status: GithubUpdateStatus.updateAvailable,
                    latestVersion: 'v1.0.9',
                    releaseNotes: 'Guided Windows installer and OTA.',
                    releaseUrl:
                        'https://github.com/ivan0525/Pomelo/releases/tag/v1.0.9',
                    downloadUrl:
                        'https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/Pomelo-v1.0.9-windows-x64-setup.exe',
                    assetName: 'Pomelo-v1.0.9-windows-x64-setup.exe',
                    assetSize: 24 * 1024 * 1024,
                  ),
                  strings: strings,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('New Version v1.0.9'), findsOneWidget);
        expect(find.text('Installer size: 24.0 MB'), findsOneWidget);
        expect(find.text('Guided Windows installer and OTA.'), findsOneWidget);
        expect(find.text('Later'), findsOneWidget);
        expect(find.text('Open in Browser'), findsOneWidget);
        expect(find.text('Update Now'), findsOneWidget);
      },
    );

    test(
      'WindowsVpnBridge validates YAML via compiled pomelo-core.exe when available',
      () async {
        final exePath = p.join(
          Directory.current.path,
          'windows',
          'runner',
          'resources',
          'core',
          'pomelo-core.exe',
        );
        if (!Platform.isWindows || !File(exePath).existsSync()) {
          return;
        }

        final tempDir = await Directory.systemTemp.createTemp(
          'pomelo_win_test_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final validFile = File(p.join(tempDir.path, 'valid.yaml'));
        await validFile.writeAsString(_sampleYaml);

        final invalidFile = File(p.join(tempDir.path, 'invalid.yaml'));
        await invalidFile.writeAsString(':\n\t[invalid_yaml');

        final bridge = WindowsVpnBridge(coreExecutablePath: exePath);
        final okResult = await bridge.validateConfig(
          configPath: validFile.path,
          homeDir: tempDir.path,
        );
        expect(okResult, isNull);

        final errResult = await bridge.validateConfig(
          configPath: invalidFile.path,
          homeDir: tempDir.path,
        );
        expect(errResult, isNotNull);
        expect(errResult, isNotEmpty);
      },
    );
  });
}
