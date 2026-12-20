import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pomelo/core/models/settings_models.dart';
import 'package:pomelo/core/services/app_update_service.dart';
import 'package:pomelo/l10n/app_strings.dart';
import 'package:pomelo/state/pomelo_providers.dart';
import 'package:pomelo/theme/pomelo_theme.dart';
import 'package:pomelo/widgets/android_ota_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this.handler);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  )
  handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options, requestStream, cancelFuture);

  @override
  void close({bool force = false}) {}
}

void main() {
  group('AppUpdateService', () {
    test(
      'compareVersions handles leading v, patch differences, and suffixes',
      () {
        expect(
          AppUpdateService.compareVersions('v1.0.1', '1.0.0'),
          greaterThan(0),
        );
        expect(
          AppUpdateService.compareVersions('1.2.0', 'v1.1.9'),
          greaterThan(0),
        );
        expect(
          AppUpdateService.compareVersions('v2.0.0', 'v1.9.9'),
          greaterThan(0),
        );
        expect(AppUpdateService.compareVersions('v1.0.0+12', '1.0.0'), 0);
        expect(AppUpdateService.compareVersions('1.0.0-beta', 'v1.0.0'), 0);
        expect(
          AppUpdateService.compareVersions('v1.0.0', 'v1.0.2'),
          lessThan(0),
        );
      },
    );

    test(
      'pickApkAssetUrl prefers matching ABI and falls back to first APK',
      () {
        const assets = [
          {
            'name': 'Pomelo-checksums.txt',
            'browser_download_url': 'https://example.com/checksums.txt',
          },
          {
            'name': 'app-arm64-v8a-release.apk',
            'browser_download_url':
                'https://example.com/app-arm64-v8a-release.apk',
          },
          {
            'name': 'app-x86_64-release.apk',
            'browser_download_url':
                'https://example.com/app-x86_64-release.apk',
          },
        ];

        expect(
          AppUpdateService.pickApkAssetUrl(assets, preferredAbi: 'arm64-v8a'),
          'https://example.com/app-arm64-v8a-release.apk',
        );
        expect(
          AppUpdateService.pickApkAssetUrl(assets, preferredAbi: 'x86_64'),
          'https://example.com/app-x86_64-release.apk',
        );
        expect(
          AppUpdateService.pickApkAssetUrl(assets, preferredAbi: 'armeabi-v7a'),
          'https://example.com/app-arm64-v8a-release.apk',
        );
        expect(
          AppUpdateService.pickApkAssetUrl(const [
            {
              'name': 'source.zip',
              'browser_download_url': 'https://example.com/source.zip',
            },
          ], preferredAbi: 'arm64-v8a'),
          isNull,
        );
      },
    );

    test(
      'pickWindowsAsset prefers setup .exe over portable .zip and extracts metadata',
      () {
        const sha =
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
        const assets = [
          {
            'name': 'Pomelo-v1.0.9-windows-x64.zip',
            'browser_download_url':
                'https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/Pomelo-v1.0.9-windows-x64.zip',
            'size': 20000000,
          },
          {
            'name': 'Pomelo-v1.0.9-windows-x64-setup.exe',
            'browser_download_url':
                'https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/Pomelo-v1.0.9-windows-x64-setup.exe',
            'size': 15432100,
            'digest': 'sha256:$sha',
          },
          {
            'name': 'SHA256SUMS-windows.txt',
            'browser_download_url':
                'https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/SHA256SUMS-windows.txt',
          },
        ];

        final picked = AppUpdateService.pickWindowsAsset(
          assets,
          preferredAbi: 'windows-x64',
        );
        expect(picked, isNotNull);
        expect(picked!.name, 'Pomelo-v1.0.9-windows-x64-setup.exe');
        expect(picked.size, 15432100);
        expect(picked.sha256, sha);
        expect(
          AppUpdateService.pickWindowsChecksumAssetUrl(assets),
          'https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/SHA256SUMS-windows.txt',
        );
      },
    );

    test(
      'parseSha256ForAsset and isWindowsInstallerUpdate behave accurately',
      () {
        final sha = 'a' * 64;
        final sums =
            '''
$sha  Pomelo-v1.0.9-windows-x64-setup.exe
${'b' * 64} *dist\\Pomelo-v1.0.9-windows-arm64-setup.exe
''';
        expect(
          AppUpdateService.parseSha256ForAsset(
            sums,
            'Pomelo-v1.0.9-windows-x64-setup.exe',
          ),
          sha,
        );
        expect(
          AppUpdateService.parseSha256ForAsset(
            sums,
            'Pomelo-v1.0.9-windows-arm64-setup.exe',
          ),
          'b' * 64,
        );
        expect(
          AppUpdateService.parseSha256ForAsset(sums, 'missing.exe'),
          isNull,
        );

        expect(
          AppUpdateService.isWindowsInstallerUpdate(
            const GithubReleaseUpdateResult(
              status: GithubUpdateStatus.updateAvailable,
              downloadUrl:
                  'https://example.com/Pomelo-v1.0.9-windows-x64-setup.exe',
              assetName: 'Pomelo-v1.0.9-windows-x64-setup.exe',
            ),
          ),
          isTrue,
        );
        expect(
          AppUpdateService.isWindowsInstallerUpdate(
            const GithubReleaseUpdateResult(
              status: GithubUpdateStatus.updateAvailable,
              downloadUrl: 'https://example.com/Pomelo-v1.0.9-windows-x64.zip',
              assetName: 'Pomelo-v1.0.9-windows-x64.zip',
            ),
          ),
          isFalse,
        );
      },
    );

    test(
      'downloadWindowsInstaller downloads, verifies expectedSha256, and renames atomically',
      () async {
        final bytes = Uint8List.fromList(
          utf8.encode('MZ-fake-inno-installer-payload'),
        );
        final expectedHash = sha256.convert(bytes).toString().toLowerCase();

        final dio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter((options, _, _) async {
            return ResponseBody.fromBytes(
              bytes,
              200,
              headers: {
                Headers.contentLengthHeader: ['${bytes.length}'],
              },
            );
          });

        final tempDir = await Directory.systemTemp.createTemp('pomelo_ota_ok_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        var verifyingCalled = false;
        var lastReceived = 0;
        var lastTotal = 0;

        final service = AppUpdateService(dio: dio);
        final file = await service.downloadWindowsInstaller(
          downloadUrl:
              'https://example.com/Pomelo-v1.0.9-windows-x64-setup.exe',
          assetName: 'Pomelo-v1.0.9-windows-x64-setup.exe',
          expectedSha256: expectedHash,
          destinationDir: tempDir,
          onProgress: (received, total) {
            lastReceived = received;
            lastTotal = total;
          },
          onVerifying: () => verifyingCalled = true,
        );

        expect(verifyingCalled, isTrue);
        expect(lastReceived, bytes.length);
        expect(lastTotal, bytes.length);
        expect(await file.exists(), isTrue);
        expect(p.basename(file.path), 'Pomelo-v1.0.9-windows-x64-setup.exe');
        expect(await File('${file.path}.part').exists(), isFalse);
      },
    );

    test(
      'downloadWindowsInstaller fetches SHA256SUMS-windows.txt when digest missing',
      () async {
        final bytes = Uint8List.fromList(
          utf8.encode('MZ-installer-from-checksum-file'),
        );
        final expectedHash = sha256.convert(bytes).toString().toLowerCase();
        const assetName = 'Pomelo-v1.0.9-windows-x64-setup.exe';

        final dio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter((options, _, _) async {
            if (options.uri.toString().endsWith('.txt')) {
              return ResponseBody.fromString(
                '$expectedHash  $assetName\n',
                200,
              );
            }
            return ResponseBody.fromBytes(
              bytes,
              200,
              headers: {
                Headers.contentLengthHeader: ['${bytes.length}'],
              },
            );
          });

        final tempDir = await Directory.systemTemp.createTemp(
          'pomelo_ota_sum_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final service = AppUpdateService(dio: dio);
        final file = await service.downloadWindowsInstaller(
          downloadUrl: 'https://example.com/$assetName',
          assetName: assetName,
          checksumUrl: 'https://example.com/SHA256SUMS-windows.txt',
          destinationDir: tempDir,
        );

        expect(await file.exists(), isTrue);
      },
    );

    test(
      'downloadWindowsInstaller rejects SHA-256 mismatch, missing checksum, and non-HTTPS URLs',
      () async {
        final bytes = Uint8List.fromList(utf8.encode('MZ-tampered-payload'));
        final dio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter((options, _, _) async {
            return ResponseBody.fromBytes(
              bytes,
              200,
              headers: {
                Headers.contentLengthHeader: ['${bytes.length}'],
              },
            );
          });

        final tempDir = await Directory.systemTemp.createTemp(
          'pomelo_ota_err_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final service = AppUpdateService(dio: dio);

        await expectLater(
          service.downloadWindowsInstaller(
            downloadUrl: 'https://example.com/Pomelo-setup.exe',
            assetName: 'Pomelo-setup.exe',
            expectedSha256: '0' * 64,
            destinationDir: tempDir,
          ),
          throwsA(isA<UpdateVerificationException>()),
        );
        expect(
          await File(p.join(tempDir.path, 'Pomelo-setup.exe.part')).exists(),
          isFalse,
        );

        await expectLater(
          service.downloadWindowsInstaller(
            downloadUrl: 'https://example.com/Pomelo-setup.exe',
            assetName: 'Pomelo-setup.exe',
            destinationDir: tempDir,
            requireChecksum: true,
          ),
          throwsA(isA<UpdateVerificationException>()),
        );

        await expectLater(
          service.downloadWindowsInstaller(
            downloadUrl: 'http://example.com/Pomelo-setup.exe',
            assetName: 'Pomelo-setup.exe',
            destinationDir: tempDir,
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'checkGithubRelease isolates Windows and Android updates from other platforms, drafts, and wrong arch',
      () async {
        final releases = [
          {
            'tag_name': 'v1.2.0',
            'draft': true,
            'prerelease': false,
            'assets': [
              {
                'name': 'Pomelo-v1.2.0-windows-x64-setup.exe',
                'browser_download_url': 'https://example.com/120.exe',
              },
              {
                'name': 'Pomelo-v1.2.0-arm64-v8a.apk',
                'browser_download_url': 'https://example.com/120.apk',
              },
            ],
          },
          {
            'tag_name': 'v1.1.9-beta.1',
            'draft': false,
            'prerelease': true,
            'assets': [
              {
                'name': 'Pomelo-v1.1.9-windows-x64-setup.exe',
                'browser_download_url': 'https://example.com/119.exe',
              },
            ],
          },
          {
            'tag_name': 'v1.1.8',
            'draft': false,
            'prerelease': false,
            'html_url': 'https://github.com/ivan0525/Pomelo/releases/tag/v1.1.8',
            'body': 'macOS-only release',
            'assets': [
              {
                'name': 'Pomelo-v1.1.8-macos-arm64.dmg',
                'browser_download_url': 'https://example.com/118-arm64.dmg',
              },
            ],
          },
          {
            'tag_name': 'v1.1.7',
            'draft': false,
            'prerelease': false,
            'html_url': 'https://github.com/ivan0525/Pomelo/releases/tag/v1.1.7',
            'body': 'Android + Windows ARM64 only',
            'assets': [
              {
                'name': 'Pomelo-v1.1.7-arm64-v8a.apk',
                'browser_download_url': 'https://example.com/117-arm64.apk',
              },
              {
                'name': 'Pomelo-v1.1.7-windows-arm64-setup.exe',
                'browser_download_url': 'https://example.com/117-win-arm64.exe',
              },
            ],
          },
          {
            'tag_name': 'v1.1.4',
            'draft': false,
            'prerelease': false,
            'assets': [
              {
                'name': 'Pomelo-v1.1.4-windows-x64-setup.exe',
                'browser_download_url': 'https://example.com/114.exe',
              },
            ],
          },
          {
            'tag_name': 'v1.1.5',
            'draft': false,
            'prerelease': false,
            'html_url': 'https://github.com/ivan0525/Pomelo/releases/tag/v1.1.5',
            'body': 'Windows x64 release',
            'assets': [
              {
                'name': 'Pomelo-v1.1.5-windows-x64-setup.exe',
                'browser_download_url': 'https://example.com/115.exe',
                'size': 12345,
              },
              {
                'name': 'SHA256SUMS-windows.txt',
                'browser_download_url': 'https://example.com/115-sums.txt',
              },
            ],
          },
        ];

        Uri? requestedUri;
        final dio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter((options, _, _) async {
            requestedUri = options.uri;
            return ResponseBody.fromString(
              jsonEncode(releases),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          });
        final service = AppUpdateService(dio: dio);

        // Windows x64 on 1.1.5 ignores v1.1.8 (macOS), v1.1.7 (Android + win-arm64), draft/prerelease
        final winUpToDate = await service.checkGithubRelease(
          currentVersion: '1.1.5',
          preferredAbi: 'windows-x64',
          targetPlatform: GithubReleaseTarget.windows,
        );
        expect(requestedUri?.path.endsWith('/releases'), isTrue);
        expect(winUpToDate.status, GithubUpdateStatus.upToDate);
        expect(winUpToDate.latestVersion, 'v1.1.5');

        // Windows x64 on 1.1.4 gets v1.1.5 (highest SemVer even when listed after v1.1.4)
        final winUpdate = await service.checkGithubRelease(
          currentVersion: '1.1.4',
          preferredAbi: 'windows-x64',
          targetPlatform: GithubReleaseTarget.windows,
        );
        expect(winUpdate.status, GithubUpdateStatus.updateAvailable);
        expect(winUpdate.latestVersion, 'v1.1.5');
        expect(winUpdate.downloadUrl, 'https://example.com/115.exe');
        expect(winUpdate.releaseNotes, 'Windows x64 release');

        // Android skips v1.1.8 (macOS) and picks v1.1.7 APK
        final andUpdate = await service.checkGithubRelease(
          currentVersion: '1.1.5',
          preferredAbi: 'arm64-v8a',
          targetPlatform: GithubReleaseTarget.android,
        );
        expect(andUpdate.status, GithubUpdateStatus.updateAvailable);
        expect(andUpdate.latestVersion, 'v1.1.7');
        expect(andUpdate.downloadUrl, 'https://example.com/117-arm64.apk');

        // Android already on 1.1.7 is up to date despite v1.1.8 macOS
        final andUpToDate = await service.checkGithubRelease(
          currentVersion: '1.1.7',
          preferredAbi: 'arm64-v8a',
          targetPlatform: GithubReleaseTarget.android,
        );
        expect(andUpToDate.status, GithubUpdateStatus.upToDate);
        expect(andUpToDate.latestVersion, 'v1.1.7');

        // Returns noReleases when no release carries the platform's asset
        final emptyDio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter((_, _, _) async {
            return ResponseBody.fromString(
              jsonEncode([releases[2]]), // macOS-only
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          });
        final emptyService = AppUpdateService(dio: emptyDio);
        final noWin = await emptyService.checkGithubRelease(
          currentVersion: '1.1.5',
          preferredAbi: 'windows-x64',
          targetPlatform: GithubReleaseTarget.windows,
        );
        expect(noWin.status, GithubUpdateStatus.noReleases);
      },
    );

    test(
      'pickApkAsset extracts metadata and downloadAndroidApk verifies SHA-256',
      () async {
        final apkBytes = Uint8List.fromList(utf8.encode('fake-apk-payload'));
        final validSha = sha256.convert(apkBytes).toString();
        final assets = [
          {
            'name': 'Pomelo-v1.1.9-arm64-v8a.apk',
            'browser_download_url':
                'https://example.com/Pomelo-v1.1.9-arm64-v8a.apk',
            'size': apkBytes.length,
            'digest': 'sha256:$validSha',
          },
          {
            'name': 'SHA256SUMS.txt',
            'browser_download_url': 'https://example.com/SHA256SUMS.txt',
          },
        ];

        final picked = AppUpdateService.pickApkAsset(
          assets,
          preferredAbi: 'arm64-v8a',
        );
        expect(picked, isNotNull);
        expect(picked!.name, 'Pomelo-v1.1.9-arm64-v8a.apk');
        expect(picked.size, apkBytes.length);
        expect(picked.sha256, validSha);
        expect(
          AppUpdateService.pickAndroidChecksumAssetUrl(assets),
          'https://example.com/SHA256SUMS.txt',
        );
        expect(
          AppUpdateService.isAndroidApkUpdate(
            GithubReleaseUpdateResult(
              status: GithubUpdateStatus.updateAvailable,
              downloadUrl: picked.url,
              assetName: picked.name,
            ),
          ),
          isTrue,
        );

        final dio = Dio()
          ..httpClientAdapter = _FakeHttpClientAdapter((options, _, _) async {
            if (options.uri.path.endsWith('SHA256SUMS.txt')) {
              return ResponseBody.fromString(
                '$validSha  Pomelo-v1.1.9-arm64-v8a.apk\n',
                200,
              );
            }
            return ResponseBody.fromBytes(apkBytes, 200);
          });
        final service = AppUpdateService(dio: dio);
        final tempDir = await Directory.systemTemp.createTemp('pomelo-apk-');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final apk = await service.downloadAndroidApk(
          downloadUrl: picked.url,
          assetName: picked.name,
          checksumUrl: 'https://example.com/SHA256SUMS.txt',
          destinationDir: tempDir,
        );
        expect(await apk.exists(), isTrue);
        expect(p.basename(apk.path), 'Pomelo-v1.1.9-arm64-v8a.apk');
        expect(await apk.readAsBytes(), apkBytes);

        await expectLater(
          service.downloadAndroidApk(
            downloadUrl: picked.url,
            assetName: picked.name,
            expectedSha256: '0' * 64,
            destinationDir: tempDir,
          ),
          throwsA(isA<UpdateVerificationException>()),
        );
      },
    );

    testWidgets(
      'AndroidOtaUpdateDialog hides release notes and shows version, size, and actions',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final strings = AppStrings.resolve(
          AppLocalePreference.zh,
          const Locale('zh'),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: PomeloTheme.build(Brightness.light),
              home: Scaffold(
                body: AndroidOtaUpdateDialog(
                  release: const GithubReleaseUpdateResult(
                    status: GithubUpdateStatus.updateAvailable,
                    latestVersion: 'v1.1.9',
                    releaseNotes: 'SECRET_CHANGELOG_LINE_SHOULD_NOT_SHOW',
                    releaseUrl:
                        'https://github.com/ivan0525/Pomelo/releases/tag/v1.1.9',
                    downloadUrl:
                        'https://github.com/ivan0525/Pomelo/releases/download/v1.1.9/Pomelo-v1.1.9-arm64-v8a.apk',
                    assetName: 'Pomelo-v1.1.9-arm64-v8a.apk',
                    assetSize: 28 * 1024 * 1024,
                  ),
                  strings: strings,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('发现新版本 v1.1.9'), findsOneWidget);
        expect(find.text('安装包大小：28.0 MB'), findsOneWidget);
        expect(find.text('SECRET_CHANGELOG_LINE_SHOULD_NOT_SHOW'), findsNothing);
        expect(find.text('稍后'), findsOneWidget);
        expect(find.text('浏览器下载'), findsOneWidget);
        expect(find.text('立即更新'), findsOneWidget);
      },
    );
  });
}
