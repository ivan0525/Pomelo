import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../models/settings_models.dart';

class AdBlockRuleException implements Exception {
  const AdBlockRuleException(this.message);

  final String message;

  @override
  String toString() => 'AdBlockRuleException: $message';
}

typedef AdBlockByteFetcher = Future<Uint8List> Function(Uri url);

class AdBlockRuleService {
  AdBlockRuleService({
    AdBlockByteFetcher? fetcher,
    Dio? dio,
  }) : _fetcher = fetcher ?? _buildDefaultFetcher(dio);

  final AdBlockByteFetcher _fetcher;

  static AdBlockByteFetcher _buildDefaultFetcher(Dio? dio) {
    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 15),
            responseType: ResponseType.bytes,
          ),
        );
    return (Uri url) async {
      final response = await client.getUri<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        throw AdBlockRuleException('HTTP $status from $url');
      }
      final data = response.data;
      if (data == null) {
        throw AdBlockRuleException('Empty response from $url');
      }
      return data is Uint8List ? data : Uint8List.fromList(data);
    };
  }

  /// Validates Mihomo `.mrs` binary header (Zstandard magic: 28 B5 2F FD, min 16 bytes).
  static bool isValidMrsBinary(Uint8List bytes) {
    return bytes.length >= 16 &&
        bytes[0] == 0x28 &&
        bytes[1] == 0xB5 &&
        bytes[2] == 0x2F &&
        bytes[3] == 0xFD;
  }

  static File cachedFile(Directory homeDir, AdBlockPreset preset) {
    return File(p.join(homeDir.path, 'rulesets', preset.fileName));
  }

  static Future<bool> hasValidCache(
    Directory homeDir,
    AdBlockPreset preset,
  ) async {
    final file = cachedFile(homeDir, preset);
    if (!await file.exists()) return false;
    try {
      final raf = await file.open();
      try {
        final header = await raf.read(16);
        return isValidMrsBinary(header);
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  Future<File> ensureRuleSet(
    Directory homeDir,
    AdBlockPreset preset, {
    bool forceRefresh = false,
  }) async {
    final target = cachedFile(homeDir, preset);
    if (!forceRefresh && await hasValidCache(homeDir, preset)) {
      return target;
    }

    await target.parent.create(recursive: true);
    final errors = <String>[];

    for (final rawUrl in preset.urls) {
      final uri = Uri.parse(rawUrl);
      try {
        final bytes = await _fetcher(uri);
        if (!isValidMrsBinary(bytes)) {
          errors.add('$rawUrl: invalid .mrs binary (${bytes.length} bytes)');
          continue;
        }
        final tmp = File(
          '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
        );
        try {
          await tmp.writeAsBytes(bytes, flush: true);
          await tmp.rename(target.path);
        } catch (e) {
          try {
            if (await tmp.exists()) await tmp.delete();
          } catch (_) {}
          rethrow;
        }
        return target;
      } catch (e) {
        errors.add('$rawUrl: $e');
      }
    }

    throw AdBlockRuleException(
      'Failed to download ${preset.value} AdBlock ruleset from all mirrors: '
      '${errors.join('; ')}',
    );
  }
}
