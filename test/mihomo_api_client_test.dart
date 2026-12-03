import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/api/mihomo_api_client.dart';
import 'package:pomelo/core/models/proxy_models.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink implements WebSocketSink {
  bool closed = false;

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWebSocketChannel implements WebSocketChannel {
  _FakeWebSocketChannel(this._controller, this._sink);

  final StreamController<dynamic> _controller;
  final _FakeWebSocketSink _sink;

  @override
  Stream<dynamic> get stream => _controller.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('MihomoApiClient', () {
    test('sends Bearer authorization and parses /version', () async {
      final adapter = _MockAdapter((options) {
        expect(options.path, '/version');
        expect(options.headers['Authorization'], 'Bearer top-secret');
        return _jsonResponse({'meta': true, 'version': 'v1.19.34'});
      });

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:19090'))
        ..httpClientAdapter = adapter;
      final client = MihomoApiClient(
        baseUrl: '127.0.0.1:19090',
        secret: 'top-secret',
        dio: dio,
      );

      final version = await client.getVersion();
      expect(version.version, 'v1.19.34');
      expect(version.meta, isTrue);
    });

    test('parses /proxies and resolves recursive outbound chain safely', () async {
      final adapter = _MockAdapter((options) {
        return _jsonResponse({
          'proxies': {
            '节点选择': {
              'name': '节点选择',
              'type': 'Selector',
              'now': '自动选择',
              'all': ['自动选择', '香港 01'],
            },
            '自动选择': {
              'name': '自动选择',
              'type': 'URLTest',
              'now': '香港 01',
              'all': ['香港 01'],
            },
            '香港 01': {
              'name': '香港 01',
              'type': 'Hysteria2',
              'udp': true,
              'history': [
                {'time': '2026-11-26T10:00:00Z', 'delay': 42},
              ],
            },
          },
        });
      });

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:19090'))
        ..httpClientAdapter = adapter;
      final client = MihomoApiClient(
        baseUrl: 'http://127.0.0.1:19090',
        secret: 'sec',
        dio: dio,
      );

      final proxies = await client.getProxies();
      expect(proxies.length, 3);
      expect(proxies['香港 01']!.shortProtocolTag, 'HY2');

      final resolved = ResolvedOutbound.resolve(proxies, '节点选择');
      expect(resolved, isNotNull);
      expect(resolved!.nodeName, '香港 01');
      expect(resolved.delay, 42);
      expect(resolved.chain, ['节点选择', '自动选择']);
    });

    test('switches mode, selects proxy, and tests group delay', () async {
      final adapter = _MockAdapter((options) {
        if (options.method == 'PATCH' && options.path == '/configs') {
          expect(options.data, {'mode': 'global'});
          return ResponseBody.fromString('', 204);
        }
        if (options.method == 'PUT' && options.path.startsWith('/proxies/')) {
          expect(options.data, {'name': '香港 01'});
          return ResponseBody.fromString('', 204);
        }
        if (options.method == 'GET' && options.path.contains('/delay')) {
          return _jsonResponse({'香港 01': 45, '日本 01': 89});
        }
        return _jsonResponse({});
      });

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:19090'))
        ..httpClientAdapter = adapter;
      final client = MihomoApiClient(
        baseUrl: 'http://127.0.0.1:19090',
        secret: 'sec',
        dio: dio,
      );

      await client.setMode(ProxyMode.global);
      await client.selectProxy('节点选择', '香港 01');
      final delays = await client.testGroupDelay(
        '节点选择',
        url: 'http://www.gstatic.com/generate_204',
      );
      expect(delays['香港 01'], 45);
      expect(delays['日本 01'], 89);
    });

    test('builds authenticated WebSocket URIs', () {
      final client = MihomoApiClient(
        baseUrl: '127.0.0.1:19090',
        secret: 'my-token',
      );
      final uri = client.buildWebSocketUri('/traffic');
      expect(uri.toString(), 'ws://127.0.0.1:19090/traffic?token=my-token');
    });

    test('parses /providers/rules and /rules', () async {
      final adapter = _MockAdapter((options) {
        if (options.path == '/providers/rules') {
          return _jsonResponse({
            'providers': {
              'youtube': {
                'name': 'youtube',
                'behavior': 'domain',
                'vehicleType': 'HTTP',
                'ruleCount': 128,
              },
            },
          });
        }
        return _jsonResponse({
          'rules': [
            {
              'type': 'DOMAIN-SUFFIX',
              'payload': 'openai.com',
              'proxy': '🤖 AI 专用',
            },
          ],
        });
      });

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:19090'))
        ..httpClientAdapter = adapter;
      final client = MihomoApiClient(
        baseUrl: 'http://127.0.0.1:19090',
        secret: 'sec',
        dio: dio,
      );

      final providers = await client.getRuleProviders();
      expect(providers.length, 1);
      expect(providers.first.ruleCount, 128);

      final rules = await client.getRules();
      expect(rules.length, 1);
      expect(rules.first.displayText, 'DOMAIN-SUFFIX,openai.com');
      expect(rules.first.proxy, '🤖 AI 专用');
    });

    test('watchTraffic reconnects automatically after stream close and stops on cancel', () async {
      final controllers = <StreamController<dynamic>>[];
      final sinks = <_FakeWebSocketSink>[];
      var connectCount = 0;

      final client = MihomoApiClient(
        baseUrl: '127.0.0.1:19090',
        secret: 'sec',
        wsReconnectInitialDelay: const Duration(milliseconds: 10),
        wsReconnectMaxDelay: const Duration(milliseconds: 20),
        webSocketFactory: (_) {
          connectCount++;
          final ctrl = StreamController<dynamic>();
          final sink = _FakeWebSocketSink();
          controllers.add(ctrl);
          sinks.add(sink);
          return _FakeWebSocketChannel(ctrl, sink);
        },
      );

      final downValues = <int>[];
      final sub = client.watchTraffic().listen((sample) {
        downValues.add(sample.downBytesPerSec);
      });

      expect(connectCount, 1);
      controllers[0].add('{"up": 100, "down": 250}');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(downValues, [250]);

      // Simulate unexpected WebSocket disconnect
      await controllers[0].close();
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(connectCount, greaterThanOrEqualTo(2));
      controllers[1].add('{"up": 300, "down": 900}');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(downValues, [250, 900]);

      await sub.cancel();
      expect(sinks.last.closed, isTrue);

      final countAfterCancel = connectCount;
      await controllers[1].close();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(connectCount, countAfterCancel);
    });
  });
}
