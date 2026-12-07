import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum GithubUpdateStatus { upToDate, updateAvailable, noReleases, error }

class UpdateVerificationException implements Exception {
  const UpdateVerificationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WindowsReleaseAsset {
  const WindowsReleaseAsset({
    required this.name,
    required this.url,
    this.size,
    this.sha256,
  });

  final String name;
  final String url;
  final int? size;
  final String? sha256;
}

class GithubReleaseUpdateResult {
  const GithubReleaseUpdateResult({
    required this.status,
    this.latestVersion,
    this.releaseNotes,
    this.releaseUrl,
    this.downloadUrl,
    this.assetName,
    this.assetSize,
    this.checksumUrl,
    this.expectedSha256,
    this.errorMessage,
  });

  final GithubUpdateStatus status;
  final String? latestVersion;
  final String? releaseNotes;
  final String? releaseUrl;
  final String? downloadUrl;
  final String? assetName;
  final int? assetSize;
  final String? checksumUrl;
  final String? expectedSha256;
  final String? errorMessage;
}

/// Dual-channel distribution & update coordinator.
/// - `DIST_CHANNEL=play` (default): uses Google Play In-App Updates API.
/// - `DIST_CHANNEL=direct`: checks GitHub Releases for newer builds & Windows OTA.
class AppUpdateService {
  AppUpdateService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 10),
              headers: const {
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'Pomelo-App',
              },
            ),
          );

  static const String distChannel = String.fromEnvironment(
    'DIST_CHANNEL',
    defaultValue: 'play',
  );
  static const String githubRepo = String.fromEnvironment(
    'GITHUB_REPO',
    defaultValue: 'ivan0525/Pomelo',
  );

  static bool get isDirectChannel => distChannel.toLowerCase() == 'direct';
  static bool get isPlayChannel => !isDirectChannel;
  static String get channelDisplayName =>
      isDirectChannel ? 'GitHub' : 'Google Play';

  static final RegExp _sha256HexRegex = RegExp(r'^[a-f0-9]{64}$');
  static final RegExp _checksumLineRegex = RegExp(
    r'^([a-fA-F0-9]{64})\s+\*?(.+)$',
  );

  final Dio _dio;

  /// Compares two semantic version strings (ignoring leading `v`, `-prerelease`, `+build`).
  /// Returns `> 0` if [a] > [b], `< 0` if [a] < [b], `0` if equal.
  static int compareVersions(String a, String b) {
    final pa = _parseNumericParts(a);
    final pb = _parseNumericParts(b);
    final maxLen = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < maxLen; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static List<int> _parseNumericParts(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx >= 0) cleaned = cleaned.substring(0, plusIdx);
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx >= 0) cleaned = cleaned.substring(0, dashIdx);
    return cleaned
        .split('.')
        .map((segment) => int.tryParse(segment.trim()) ?? 0)
        .toList();
  }

  static String? _normalizeSha256(String? raw) {
    if (raw == null) return null;
    var cleaned = raw.trim().toLowerCase();
    if (cleaned.startsWith('sha256:')) {
      cleaned = cleaned.substring('sha256:'.length).trim();
    }
    if (_sha256HexRegex.hasMatch(cleaned)) {
      return cleaned;
    }
    return null;
  }

  /// Picks the matching `.apk` download URL for [preferredAbi] from GitHub release assets,
  /// falling back to the first `.apk` asset if no ABI-specific match exists.
  static String? pickApkAssetUrl(List<dynamic> assets, {String? preferredAbi}) {
    String? fallbackApk;
    final normalizedAbi = preferredAbi?.trim().toLowerCase() ?? '';

    for (final raw in assets) {
      if (raw is! Map) continue;
      final name = (raw['name']?.toString() ?? '').toLowerCase();
      final url = raw['browser_download_url']?.toString() ?? '';
      if (!name.endsWith('.apk') || url.isEmpty) continue;
      fallbackApk ??= url;
      if (normalizedAbi.isNotEmpty && name.contains(normalizedAbi)) {
        return url;
      }
    }
    return fallbackApk;
  }

  /// Picks the best Windows installer (`.exe`) or portable archive (`.zip`) asset
  /// from GitHub release assets.
  static WindowsReleaseAsset? pickWindowsAsset(
    List<dynamic> assets, {
    String? preferredAbi,
  }) {
    final arch = preferredAbi?.toLowerCase().contains('arm64') == true
        ? 'arm64'
        : 'x64';

    WindowsReleaseAsset? best;
    var bestPriority = 99;

    for (final raw in assets) {
      if (raw is! Map) continue;
      final originalName = (raw['name']?.toString() ?? '').trim();
      final name = originalName.toLowerCase();
      final url = (raw['browser_download_url']?.toString() ?? '').trim();
      if (originalName.isEmpty || url.isEmpty) continue;

      final isWindowsAsset = name.contains('windows') || name.contains('-win');
      if (!isWindowsAsset) continue;

      final isExe = name.endsWith('.exe');
      final isZip = name.endsWith('.zip');
      if (!isExe && !isZip) continue;

      final matchesArch = name.contains(arch);
      final isInstallerName =
          name.contains('setup') || name.contains('installer');

      int priority;
      if (isExe && matchesArch && isInstallerName) {
        priority = 1;
      } else if (isExe && matchesArch) {
        priority = 2;
      } else if (isZip && matchesArch) {
        priority = 3;
      } else if (isExe && isInstallerName) {
        priority = 4;
      } else if (isExe) {
        priority = 5;
      } else {
        priority = 6;
      }

      if (priority < bestPriority) {
        bestPriority = priority;
        best = WindowsReleaseAsset(
          name: originalName,
          url: url,
          size: (raw['size'] as num?)?.toInt(),
          sha256: _normalizeSha256(raw['digest']?.toString()),
        );
        if (priority == 1) {
          return best;
        }
      }
    }
    return best;
  }

  /// Picks the matching Windows archive or installer asset URL from GitHub release assets.
  static String? pickWindowsAssetUrl(
    List<dynamic> assets, {
    String? preferredAbi,
  }) {
    return pickWindowsAsset(assets, preferredAbi: preferredAbi)?.url;
  }

  /// Picks the SHA-256 checksum asset URL for Windows releases.
  static String? pickWindowsChecksumAssetUrl(List<dynamic> assets) {
    String? fallbackUrl;
    for (final raw in assets) {
      if (raw is! Map) continue;
      final name = (raw['name']?.toString() ?? '').trim().toLowerCase();
      final url = (raw['browser_download_url']?.toString() ?? '').trim();
      if (url.isEmpty) continue;
      if (name == 'sha256sums-windows.txt') {
        return url;
      }
      if (name == 'sha256sums.txt') {
        fallbackUrl ??= url;
      }
    }
    return fallbackUrl;
  }

  /// Parses a SHA-256 checksum file (`<hex>  <filename>`) for [assetName].
  static String? parseSha256ForAsset(String sumsContent, String assetName) {
    final targetName = p.posix
        .basename(assetName.replaceAll('\\', '/'))
        .trim()
        .toLowerCase();
    if (targetName.isEmpty) return null;

    for (final rawLine in sumsContent.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = _checksumLineRegex.firstMatch(line);
      if (match == null) continue;
      final hex = match.group(1)!.toLowerCase();
      final filePart = match.group(2)!.trim();
      final lineBase = p.posix
          .basename(filePart.replaceAll('\\', '/'))
          .trim()
          .toLowerCase();
      if (lineBase == targetName) {
        return hex;
      }
    }
    return null;
  }

  /// Returns whether [result] points to a downloadable Windows `.exe` installer.
  static bool isWindowsInstallerUpdate(GithubReleaseUpdateResult result) {
    final url = result.downloadUrl;
    if (url == null || url.isEmpty) return false;
    final candidate = result.assetName ?? Uri.tryParse(url)?.path ?? url;
    return candidate.trim().toLowerCase().endsWith('.exe');
  }

  Future<GithubReleaseUpdateResult> checkGithubRelease({
    required String currentVersion,
    String? preferredAbi,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://api.github.com/repos/$githubRepo/releases/latest',
      );
      final data = response.data;
      if (data == null) {
        return const GithubReleaseUpdateResult(
          status: GithubUpdateStatus.error,
          errorMessage: 'Empty release response',
        );
      }

      final tagName = (data['tag_name']?.toString() ?? '').trim();
      final releaseUrl = (data['html_url']?.toString() ?? '').trim();
      final body = (data['body']?.toString() ?? '').trim();
      final assets = data['assets'] is List ? data['assets'] as List : const [];

      if (tagName.isEmpty) {
        return const GithubReleaseUpdateResult(
          status: GithubUpdateStatus.noReleases,
        );
      }

      if (compareVersions(tagName, currentVersion) > 0) {
        final isWindowsTarget = (preferredAbi ?? '').toLowerCase().startsWith(
          'windows',
        );
        final winAsset = isWindowsTarget
            ? pickWindowsAsset(assets, preferredAbi: preferredAbi)
            : null;
        final checksumUrl = isWindowsTarget
            ? pickWindowsChecksumAssetUrl(assets)
            : null;
        return GithubReleaseUpdateResult(
          status: GithubUpdateStatus.updateAvailable,
          latestVersion: tagName,
          releaseNotes: body,
          releaseUrl: releaseUrl.isNotEmpty
              ? releaseUrl
              : 'https://github.com/$githubRepo/releases/latest',
          downloadUrl: isWindowsTarget
              ? winAsset?.url
              : pickApkAssetUrl(assets, preferredAbi: preferredAbi),
          assetName: winAsset?.name,
          assetSize: winAsset?.size,
          checksumUrl: checksumUrl,
          expectedSha256: winAsset?.sha256,
        );
      }

      return GithubReleaseUpdateResult(
        status: GithubUpdateStatus.upToDate,
        latestVersion: tagName,
        releaseUrl: releaseUrl,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return const GithubReleaseUpdateResult(
          status: GithubUpdateStatus.noReleases,
        );
      }
      return GithubReleaseUpdateResult(
        status: GithubUpdateStatus.error,
        errorMessage: e.message ?? '$e',
      );
    } catch (e) {
      return GithubReleaseUpdateResult(
        status: GithubUpdateStatus.error,
        errorMessage: '$e',
      );
    }
  }

  /// Downloads and verifies the Windows `.exe` setup installer before execution.
  Future<File> downloadWindowsInstaller({
    required String downloadUrl,
    required String assetName,
    String? checksumUrl,
    String? expectedSha256,
    Directory? destinationDir,
    bool requireChecksum = true,
    void Function(int received, int total)? onProgress,
    void Function()? onVerifying,
    CancelToken? cancelToken,
  }) async {
    final downloadUri = Uri.tryParse(downloadUrl);
    if (downloadUri == null || !downloadUri.isScheme('https')) {
      throw ArgumentError.value(
        downloadUrl,
        'downloadUrl',
        'Installer download URL must use HTTPS.',
      );
    }

    final safeName = p.posix.basename(assetName.replaceAll('\\', '/')).trim();
    if (safeName.isEmpty ||
        safeName == '.' ||
        safeName == '..' ||
        !safeName.toLowerCase().endsWith('.exe')) {
      throw ArgumentError.value(
        assetName,
        'assetName',
        'Installer asset name must be a valid .exe filename.',
      );
    }

    final dir =
        destinationDir ??
        Directory(
          p.join((await getTemporaryDirectory()).path, 'pomelo-updates'),
        );
    await dir.create(recursive: true);

    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final lower = p.basename(entity.path).toLowerCase();
        if (lower.endsWith('.part') || lower.endsWith('.exe')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}

    final partFile = File(p.join(dir.path, '$safeName.part'));
    final finalFile = File(p.join(dir.path, safeName));

    await _dio.download(
      downloadUrl,
      partFile.path,
      cancelToken: cancelToken,
      deleteOnError: true,
      options: Options(
        receiveTimeout: const Duration(minutes: 15),
        responseType: ResponseType.stream,
      ),
      onReceiveProgress: onProgress,
    );

    onVerifying?.call();

    var resolvedExpected = _normalizeSha256(expectedSha256);
    if (resolvedExpected == null &&
        checksumUrl != null &&
        checksumUrl.isNotEmpty) {
      final checksumUri = Uri.tryParse(checksumUrl);
      if (checksumUri == null || !checksumUri.isScheme('https')) {
        try {
          if (await partFile.exists()) await partFile.delete();
        } catch (_) {}
        throw ArgumentError.value(
          checksumUrl,
          'checksumUrl',
          'Checksum URL must use HTTPS.',
        );
      }
      final resp = await _dio.get<String>(
        checksumUrl,
        cancelToken: cancelToken,
        options: Options(responseType: ResponseType.plain),
      );
      resolvedExpected = parseSha256ForAsset(resp.data ?? '', safeName);
    }

    if (resolvedExpected == null && requireChecksum) {
      try {
        if (await partFile.exists()) await partFile.delete();
      } catch (_) {}
      throw UpdateVerificationException(
        'Missing SHA-256 checksum for $safeName',
      );
    }

    final digest = await sha256.bind(partFile.openRead()).first;
    final actualHex = digest.toString().toLowerCase();
    if (resolvedExpected != null && actualHex != resolvedExpected) {
      try {
        if (await partFile.exists()) await partFile.delete();
      } catch (_) {}
      throw UpdateVerificationException('SHA-256 mismatch for $safeName');
    }

    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    await partFile.rename(finalFile.path);
    return finalFile;
  }
}
