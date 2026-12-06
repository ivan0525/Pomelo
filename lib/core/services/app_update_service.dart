import 'package:dio/dio.dart';

enum GithubUpdateStatus {
  upToDate,
  updateAvailable,
  noReleases,
  error,
}

class GithubReleaseUpdateResult {
  const GithubReleaseUpdateResult({
    required this.status,
    this.latestVersion,
    this.releaseNotes,
    this.releaseUrl,
    this.downloadUrl,
    this.errorMessage,
  });

  final GithubUpdateStatus status;
  final String? latestVersion;
  final String? releaseNotes;
  final String? releaseUrl;
  final String? downloadUrl;
  final String? errorMessage;
}

/// Dual-channel distribution & update coordinator.
/// - `DIST_CHANNEL=play` (default): uses Google Play In-App Updates API.
/// - `DIST_CHANNEL=direct`: checks GitHub Releases for newer APK builds.
class AppUpdateService {
  AppUpdateService({Dio? dio})
      : _dio = dio ??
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

  /// Picks the matching `.apk` download URL for [preferredAbi] from GitHub release assets,
  /// falling back to the first `.apk` asset if no ABI-specific match exists.
  static String? pickApkAssetUrl(
    List<dynamic> assets, {
    String? preferredAbi,
  }) {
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

  /// Picks the matching Windows archive or installer asset URL from GitHub release assets.
  static String? pickWindowsAssetUrl(
    List<dynamic> assets, {
    String? preferredAbi,
  }) {
    String? fallbackWin;
    final arch = preferredAbi?.toLowerCase().contains('arm64') == true
        ? 'arm64'
        : 'x64';

    for (final raw in assets) {
      if (raw is! Map) continue;
      final name = (raw['name']?.toString() ?? '').toLowerCase();
      final url = raw['browser_download_url']?.toString() ?? '';
      if (url.isEmpty) continue;
      final isWinArchive = name.endsWith('.zip') || name.endsWith('.exe');
      final isWindowsAsset = name.contains('windows') || name.contains('-win');
      if (!isWinArchive || !isWindowsAsset) continue;
      fallbackWin ??= url;
      if (name.contains(arch)) {
        return url;
      }
    }
    return fallbackWin;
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
        final isWindowsTarget =
            (preferredAbi ?? '').toLowerCase().startsWith('windows');
        return GithubReleaseUpdateResult(
          status: GithubUpdateStatus.updateAvailable,
          latestVersion: tagName,
          releaseNotes: body,
          releaseUrl: releaseUrl.isNotEmpty
              ? releaseUrl
              : 'https://github.com/$githubRepo/releases/latest',
          downloadUrl: isWindowsTarget
              ? pickWindowsAssetUrl(assets, preferredAbi: preferredAbi)
              : pickApkAssetUrl(assets, preferredAbi: preferredAbi),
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
}
