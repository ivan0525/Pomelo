import 'package:dio/dio.dart';

import '../config/config_generator.dart';
import '../config/share_link_converter.dart';
import '../models/profile_models.dart';
import '../storage/pomelo_storage.dart';

class SubscriptionDownloadException implements Exception {
  const SubscriptionDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SubscriptionService {
  SubscriptionService({
    required this.storage,
    this.configGenerator = const ConfigGenerator(),
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 20),
                headers: const {
                  'User-Agent': 'clash.meta/mihomo-1.19.34 Pomelo/1.0',
                },
                responseType: ResponseType.plain,
              ),
            );

  final PomeloStorage storage;
  final ConfigGenerator configGenerator;
  final Dio _dio;

  /// Downloads, validates, and stores a remote Clash YAML subscription.
  Future<Profile> importFromUrl({
    required String url,
    String? customName,
    String? existingId,
    bool isEn = false,
  }) async {
    final trimmedUrl = url.trim();
    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      throw SubscriptionDownloadException(
        isEn ? 'Please enter a valid HTTP/HTTPS URL' : '请输入有效的 HTTP/HTTPS 订阅链接',
      );
    }

    Response<String> response;
    try {
      response = await _dio.get<String>(trimmedUrl);
    } on DioException catch (e) {
      final errDetail = e.message ?? e.type.name;
      throw SubscriptionDownloadException(
        isEn ? 'Subscription download failed: $errDetail' : '订阅拉取失败：$errDetail',
      );
    }

    var rawYaml = response.data ?? '';
    var validation = configGenerator.validateRawYaml(rawYaml, isEn: isEn);
    if (!validation.isValid) {
      // Automatically convert Base64 / share-link subscriptions into mihomo YAML
      final converted =
          const ShareLinkConverter().tryConvertToClashYaml(rawYaml, isEn: isEn);
      if (converted != null) {
        rawYaml = converted;
        validation = configGenerator.validateRawYaml(rawYaml, isEn: isEn);
      }
    }
    if (!validation.isValid) {
      throw SubscriptionDownloadException(
        validation.error ??
            (isEn
                ? 'Invalid subscription format (Clash YAML or Base64 links required)'
                : '订阅配置格式无效（支持 Clash YAML 与 Base64 节点订阅）'),
      );
    }

    final userInfoHeader = response.headers.value('subscription-userinfo');
    final dispositionHeader = response.headers.value('content-disposition');
    final intervalHeader = response.headers.value('profile-update-interval');

    final userInfo = SubscriptionUserInfo.parseHeader(userInfoHeader);
    final headerName = _parseFileName(dispositionHeader);
    final resolvedName = (customName != null && customName.trim().isNotEmpty)
        ? customName.trim()
        : (headerName ?? uri.host);

    final id = existingId ?? 'prof-${DateTime.now().millisecondsSinceEpoch}';
    final file = await storage.writeProfileFile(id, rawYaml);

    return Profile(
      id: id,
      name: resolvedName,
      url: trimmedUrl,
      filePath: file.path,
      updatedAt: DateTime.now(),
      userInfo: userInfo,
      autoUpdateIntervalHours: int.tryParse(intervalHeader ?? ''),
      nodeCount: validation.nodeCount,
    );
  }

  /// Validates and imports a local Clash/mihomo YAML or share-link bundle.
  Future<Profile> importFromLocalYaml({
    required String name,
    required String rawYaml,
    bool isEn = false,
  }) async {
    var content = rawYaml;
    var validation = configGenerator.validateRawYaml(content, isEn: isEn);
    if (!validation.isValid) {
      final converted =
          const ShareLinkConverter().tryConvertToClashYaml(content, isEn: isEn);
      if (converted != null) {
        content = converted;
        validation = configGenerator.validateRawYaml(content, isEn: isEn);
      }
    }
    if (!validation.isValid) {
      throw SubscriptionDownloadException(
        validation.error ??
            (isEn ? 'Invalid configuration format' : '配置文件格式无效'),
      );
    }

    final id = 'prof-local-${DateTime.now().millisecondsSinceEpoch}';
    final file = await storage.writeProfileFile(id, content);
    final resolvedName =
        name.trim().isNotEmpty ? name.trim() : (isEn ? 'Local Profile' : '本地配置');

    return Profile(
      id: id,
      name: resolvedName,
      filePath: file.path,
      updatedAt: DateTime.now(),
      nodeCount: validation.nodeCount,
    );
  }

  static String? _parseFileName(String? contentDisposition) {
    if (contentDisposition == null || contentDisposition.isEmpty) return null;
    final utf8Match = RegExp(r"filename\*=UTF-8''([^;\s]+)", caseSensitive: false)
        .firstMatch(contentDisposition);
    if (utf8Match != null) {
      try {
        return Uri.decodeComponent(utf8Match.group(1)!).replaceAll('.yaml', '');
      } catch (_) {}
    }
    final plainMatch = RegExp(r'filename="?([^";]+)"?', caseSensitive: false)
        .firstMatch(contentDisposition);
    if (plainMatch != null) {
      return plainMatch.group(1)!.replaceAll('.yaml', '').trim();
    }
    return null;
  }
}
