import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/proxy_models.dart';
import '../models/telemetry_models.dart';

class MihomoVersion {
  const MihomoVersion({
    required this.version,
    this.meta = true,
  });

  final String version;
  final bool meta;

  factory MihomoVersion.fromJson(Map<String, dynamic> json) {
    return MihomoVersion(
      version: (json['version'] as String?) ?? 'unknown',
      meta: json['meta'] != false,
    );
  }
}

class MihomoApiException implements Exception {
  const MihomoApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'MihomoApiException(statusCode: $statusCode, message: $message)';
}

/// Unified HTTP + WebSocket client for mihomo's external-controller API.
class MihomoApiClient {
  MihomoApiClient({
    required String baseUrl,
    required String secret,
    Dio? dio,
    WebSocketChannel Function(Uri uri)? webSocketFactory,
    this.wsReconnectInitialDelay = const Duration(seconds: 1),
    this.wsReconnectMaxDelay = const Duration(seconds: 5),
  })  : _baseUrl = _normalizeBaseUrl(baseUrl),
        _secret = secret,
        _webSocketFactory = webSocketFactory ?? WebSocketChannel.connect,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: _normalizeBaseUrl(baseUrl),
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 15),
                headers: secret.isNotEmpty
                    ? {'Authorization': 'Bearer $secret'}
                    : null,
              ),
            );

  final String _baseUrl;
  final String _secret;
  final Dio _dio;
  final WebSocketChannel Function(Uri uri) _webSocketFactory;
  final Duration wsReconnectInitialDelay;
  final Duration wsReconnectMaxDelay;

  String get baseUrl => _baseUrl;

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    if (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Options get _authOptions => Options(
        headers:
            _secret.isNotEmpty ? {'Authorization': 'Bearer $_secret'} : null,
      );

  Future<MihomoVersion> getVersion() async {
    final data = await _getJson('/version');
    return MihomoVersion.fromJson(data);
  }

  Future<Map<String, dynamic>> getConfigs() async {
    return _getJson('/configs');
  }

  Future<void> patchConfigs(Map<String, dynamic> patch) async {
    try {
      await _dio.patch<void>(
        '/configs',
        data: patch,
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('PATCH /configs failed', e);
    }
  }

  Future<void> setMode(ProxyMode mode) {
    return patchConfigs({'mode': mode.apiValue});
  }

  Future<void> reloadConfig(String configPath, {bool force = true}) async {
    try {
      await _dio.put<void>(
        '/configs',
        queryParameters: {'force': force.toString()},
        data: {'path': configPath},
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('PUT /configs failed', e);
    }
  }

  Future<Map<String, ProxyNode>> getProxies() async {
    final data = await _getJson('/proxies');
    final rawProxies = data['proxies'];
    if (rawProxies is! Map<String, dynamic>) {
      return const {};
    }
    final result = <String, ProxyNode>{};
    rawProxies.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        result[key] = ProxyNode.fromJson(key, value);
      }
    });
    return result;
  }

  Future<void> selectProxy(String groupName, String proxyName) async {
    try {
      final encodedGroup = Uri.encodeComponent(groupName);
      await _dio.put<void>(
        '/proxies/$encodedGroup',
        data: {'name': proxyName},
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('PUT /proxies/$groupName failed', e);
    }
  }

  /// Releases a manually pinned node on a URLTest/Fallback group back to auto selection.
  Future<void> unfixProxy(String groupName) async {
    try {
      final encodedGroup = Uri.encodeComponent(groupName);
      await _dio.delete<void>(
        '/proxies/$encodedGroup',
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('DELETE /proxies/$groupName failed', e);
    }
  }

  /// Tests a single proxy node latency. Returns delay in ms, or -1 on timeout/error.
  Future<int> testProxyDelay(
    String proxyName, {
    required String url,
    int timeoutMs = 5000,
  }) async {
    try {
      final encodedName = Uri.encodeComponent(proxyName);
      final response = await _dio.get<Map<String, dynamic>>(
        '/proxies/$encodedName/delay',
        queryParameters: {
          'url': url,
          'timeout': timeoutMs,
        },
        options: _authOptions.copyWith(
          receiveTimeout: Duration(milliseconds: timeoutMs + 3000),
        ),
      );
      final delay = (response.data?['delay'] as num?)?.toInt();
      return (delay != null && delay > 0) ? delay : -1;
    } on DioException {
      return -1;
    }
  }

  /// Tests all nodes in a proxy group concurrently via mihomo `/group/{name}/delay`.
  Future<Map<String, int>> testGroupDelay(
    String groupName, {
    required String url,
    int timeoutMs = 5000,
  }) async {
    try {
      final encodedGroup = Uri.encodeComponent(groupName);
      final response = await _dio.get<Map<String, dynamic>>(
        '/group/$encodedGroup/delay',
        queryParameters: {
          'url': url,
          'timeout': timeoutMs,
        },
        options: _authOptions.copyWith(
          receiveTimeout: Duration(milliseconds: timeoutMs + 5000),
        ),
      );
      final data = response.data ?? const {};
      final result = <String, int>{};
      data.forEach((key, value) {
        if (value is num) {
          result[key] = value.toInt();
        }
      });
      return result;
    } on DioException catch (e) {
      throw _wrapError('GET /group/$groupName/delay failed', e);
    }
  }

  Future<ConnectionSnapshot> getConnections() async {
    final data = await _getJson('/connections');
    return ConnectionSnapshot.fromJson(data);
  }

  Future<void> closeConnection(String id) async {
    try {
      final encodedId = Uri.encodeComponent(id);
      await _dio.delete<void>(
        '/connections/$encodedId',
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('DELETE /connections/$id failed', e);
    }
  }

  Future<void> closeAllConnections() async {
    try {
      await _dio.delete<void>(
        '/connections',
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('DELETE /connections failed', e);
    }
  }

  Future<List<RuleProviderItem>> getRuleProviders() async {
    final data = await _getJson('/providers/rules');
    final providers = data['providers'];
    if (providers is! Map<String, dynamic>) return const [];
    final list = <RuleProviderItem>[];
    providers.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        list.add(RuleProviderItem.fromJson(key, value));
      }
    });
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<List<RoutingRuleItem>> getRules() async {
    final data = await _getJson('/rules');
    final raw = data['rules'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(RoutingRuleItem.fromJson)
        .toList();
  }

  Future<void> updateRuleProvider(String name) async {
    try {
      final encoded = Uri.encodeComponent(name);
      await _dio.put<void>(
        '/providers/rules/$encoded',
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('PUT /providers/rules/$name failed', e);
    }
  }

  Future<void> updateGeoDatabases() async {
    try {
      await _dio.post<void>(
        '/configs/geo',
        options: _authOptions,
      );
    } on DioException catch (e) {
      throw _wrapError('POST /configs/geo failed', e);
    }
  }

  Stream<TrafficSample> watchTraffic() {
    return _watchWebSocketJson('/traffic').map(TrafficSample.fromJson);
  }

  Stream<ConnectionSnapshot> watchConnections({int intervalMs = 1000}) {
    return _watchWebSocketJson(
      '/connections',
      queryParameters: {'interval': intervalMs.toString()},
    ).map(ConnectionSnapshot.fromJson);
  }

  Stream<LogEntry> watchLogs({MihomoLogLevel level = MihomoLogLevel.info}) {
    return _watchWebSocketJson(
      '/logs',
      queryParameters: {'level': level.apiValue},
    ).map(LogEntry.fromJson);
  }

  Uri buildWebSocketUri(
    String path, {
    Map<String, String>? queryParameters,
  }) {
    final httpUri = Uri.parse('$_baseUrl$path');
    final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    final params = <String, String>{
      ...?queryParameters,
      if (_secret.isNotEmpty) 'token': _secret,
    };
    return httpUri.replace(
      scheme: wsScheme,
      queryParameters: params.isEmpty ? null : params,
    );
  }

  Stream<Map<String, dynamic>> _watchWebSocketJson(
    String path, {
    Map<String, String>? queryParameters,
  }) {
    final uri = buildWebSocketUri(path, queryParameters: queryParameters);
    WebSocketChannel? channel;
    StreamSubscription<dynamic>? sub;
    Timer? reconnectTimer;
    var cancelled = false;
    var retryDelay = wsReconnectInitialDelay;
    late StreamController<Map<String, dynamic>> controller;
    late void Function() connect;

    void scheduleReconnect() {
      if (cancelled || controller.isClosed) return;
      if (reconnectTimer?.isActive == true) return;
      final delay = retryDelay;
      final nextMs = (retryDelay.inMilliseconds * 2).clamp(
        wsReconnectInitialDelay.inMilliseconds,
        wsReconnectMaxDelay.inMilliseconds,
      );
      retryDelay = Duration(milliseconds: nextMs);
      reconnectTimer = Timer(delay, () {
        reconnectTimer = null;
        connect();
      });
    }

    connect = () {
      if (cancelled || controller.isClosed) return;
      try {
        channel = _webSocketFactory(uri);
      } catch (_) {
        scheduleReconnect();
        return;
      }
      sub = channel!.stream.listen(
        (event) {
          if (event is String) {
            try {
              final decoded = jsonDecode(event);
              if (decoded is Map<String, dynamic>) {
                retryDelay = wsReconnectInitialDelay;
                if (!controller.isClosed) {
                  controller.add(decoded);
                }
              }
            } catch (_) {
              // Ignore malformed frames
            }
          }
        },
        onError: (_) {
          sub = null;
          channel = null;
          scheduleReconnect();
        },
        onDone: () {
          sub = null;
          channel = null;
          scheduleReconnect();
        },
      );
    };

    controller = StreamController<Map<String, dynamic>>(
      onListen: connect,
      onCancel: () async {
        cancelled = true;
        reconnectTimer?.cancel();
        reconnectTimer = null;
        await sub?.cancel();
        sub = null;
        await channel?.sink.close();
        channel = null;
      },
    );

    return controller.stream;
  }

  Future<Map<String, dynamic>> _getJson(String path) async {
    try {
      final response = await _dio.get<dynamic>(path, options: _authOptions);
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      if (data is String) {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
      throw MihomoApiException(
        'Unexpected response type for GET $path',
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      throw _wrapError('GET $path failed', e);
    }
  }

  MihomoApiException _wrapError(String prefix, DioException e) {
    final serverMsg = e.response?.data is Map
        ? (e.response?.data['message']?.toString() ?? e.message)
        : e.message;
    return MihomoApiException(
      '$prefix: ${serverMsg ?? e.type.name}',
      statusCode: e.response?.statusCode,
    );
  }

  void close() {
    _dio.close();
  }
}
