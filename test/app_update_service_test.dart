import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pomelo/core/services/app_update_service.dart';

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
  });
}
