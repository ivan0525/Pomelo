import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/services/app_update_service.dart';

void main() {
  group('AppUpdateService', () {
    test('compareVersions handles leading v, patch differences, and suffixes', () {
      expect(AppUpdateService.compareVersions('v1.0.1', '1.0.0'), greaterThan(0));
      expect(AppUpdateService.compareVersions('1.2.0', 'v1.1.9'), greaterThan(0));
      expect(AppUpdateService.compareVersions('v2.0.0', 'v1.9.9'), greaterThan(0));
      expect(AppUpdateService.compareVersions('v1.0.0+12', '1.0.0'), 0);
      expect(AppUpdateService.compareVersions('1.0.0-beta', 'v1.0.0'), 0);
      expect(AppUpdateService.compareVersions('v1.0.0', 'v1.0.2'), lessThan(0));
    });

    test('pickApkAssetUrl prefers matching ABI and falls back to first APK', () {
      const assets = [
        {
          'name': 'Pomelo-checksums.txt',
          'browser_download_url': 'https://example.com/checksums.txt',
        },
        {
          'name': 'app-arm64-v8a-release.apk',
          'browser_download_url': 'https://example.com/app-arm64-v8a-release.apk',
        },
        {
          'name': 'app-x86_64-release.apk',
          'browser_download_url': 'https://example.com/app-x86_64-release.apk',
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
    });
  });
}
