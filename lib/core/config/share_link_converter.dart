import 'dart:convert';

/// Parsed URI components resilient to unencoded `#fragment` text or stray `%` characters.
class _ParsedLinkParts {
  const _ParsedLinkParts({
    required this.scheme,
    required this.userInfo,
    required this.host,
    required this.port,
    required this.query,
    required this.fragment,
  });

  final String scheme;
  final String userInfo;
  final String host;
  final int port;
  final Map<String, String> query;
  final String fragment;
}

/// Converts non-Clash subscriptions (Base64 subscription lists or raw multi-line
/// `ss://`, `vmess://`, `vless://`, `trojan://`, `hy2://`, `hysteria2://` URIs)
/// into a complete, ready-to-run mihomo Clash YAML configuration.
class ShareLinkConverter {
  const ShareLinkConverter();

  static final _supportedSchemes = {
    'ss',
    'vmess',
    'vless',
    'trojan',
    'hy2',
    'hysteria2',
    'tuic',
    'wireguard',
    'wg',
  };

  /// Returns true if the text looks like one or more proxy share links
  /// (or a Base64-encoded list of share links).
  static bool looksLikeShareLinks(String input) {
    final cleaned = _stripBom(input).trim();
    if (cleaned.isEmpty) return false;

    for (final rawLine in cleaned.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim().toLowerCase();
      if (line.isEmpty) continue;
      for (final scheme in _supportedSchemes) {
        if (line.startsWith('$scheme://')) return true;
      }
    }

    if (!cleaned.contains('://')) {
      final decoded = _tryDecodeBase64Static(cleaned);
      if (decoded != null) {
        for (final rawLine in decoded.split(RegExp(r'\r?\n'))) {
          final line = rawLine.trim().toLowerCase();
          if (line.isEmpty) continue;
          for (final scheme in _supportedSchemes) {
            if (line.startsWith('$scheme://')) return true;
          }
        }
      }
    }
    return false;
  }

  /// Attempts to decode Base64 or raw share links and emit a valid Clash YAML string.
  /// Returns null if no valid proxy nodes could be parsed.
  String? tryConvertToClashYaml(String raw, {bool isEn = false}) {
    final trimmed = _stripBom(raw).trim();
    if (trimmed.isEmpty) return null;

    var candidateText = trimmed;
    if (!looksLikeLineScheme(trimmed) && !trimmed.contains('://')) {
      final decoded = _tryDecodeBase64(trimmed);
      if (decoded != null && decoded.contains('://')) {
        candidateText = _stripBom(decoded);
      }
    }

    final lines = candidateText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final proxies = <Map<String, dynamic>>[];
    final usedNames = <String>{};

    for (final line in lines) {
      final parsed = _parseSingleLink(line);
      if (parsed == null) continue;
      final baseName = (parsed['name'] as String?)?.trim();
      var uniqueName =
          (baseName != null && baseName.isNotEmpty) ? baseName : 'Node';
      var suffix = 2;
      while (!usedNames.add(uniqueName)) {
        uniqueName = '${baseName ?? "Node"} $suffix';
        suffix++;
      }
      parsed['name'] = uniqueName;
      proxies.add(parsed);
    }

    if (proxies.isEmpty) return null;
    return _buildClashYaml(proxies, isEn: isEn);
  }

  static bool looksLikeLineScheme(String input) {
    for (final rawLine in input.split(RegExp(r'\r?\n'))) {
      final lower = rawLine.trim().toLowerCase();
      if (lower.isEmpty) continue;
      for (final scheme in _supportedSchemes) {
        if (lower.startsWith('$scheme://')) return true;
      }
    }
    return false;
  }

  static String _stripBom(String text) =>
      text.startsWith('\uFEFF') ? text.substring(1) : text;

  static bool _isTruthyFlag(String? v) {
    if (v == null) return false;
    final lower = v.trim().toLowerCase();
    return lower == '1' || lower == 'true' || lower == 'yes';
  }

  static String _safeDecodeComponent(String raw) {
    if (raw.isEmpty) return '';
    try {
      return Uri.decodeComponent(raw);
    } catch (_) {
      return raw;
    }
  }

  static String _safeDecodeQueryValue(String raw) {
    if (raw.isEmpty) return '';
    try {
      return Uri.decodeQueryComponent(raw);
    } catch (_) {
      return _safeDecodeComponent(raw);
    }
  }

  _ParsedLinkParts? _parseLinkResilient(String rawLink) {
    final hashIdx = rawLink.indexOf('#');
    var preHashRaw =
        (hashIdx >= 0 ? rawLink.substring(0, hashIdx) : rawLink).trim();
    final fragment =
        hashIdx >= 0 ? _safeDecodeComponent(rawLink.substring(hashIdx + 1)) : '';

    // Decode Shadowrocket-style Base64 authorities BEFORE Uri.tryParse, because
    // Uri.tryParse lowercases hostnames and corrupts case-sensitive Base64 strings.
    final preSchemeIdx = preHashRaw.indexOf('://');
    if (preSchemeIdx > 0) {
      final schemePrefix = preHashRaw.substring(0, preSchemeIdx + 3);
      final restRaw = preHashRaw.substring(preSchemeIdx + 3);
      final endAuthIdx = restRaw.indexOf(RegExp(r'[/?]'));
      final rawAuthority =
          endAuthIdx >= 0 ? restRaw.substring(0, endAuthIdx) : restRaw;
      final rawTail = endAuthIdx >= 0 ? restRaw.substring(endAuthIdx) : '';
      if (rawAuthority.isNotEmpty &&
          !rawAuthority.contains('@') &&
          !rawAuthority.contains(':')) {
        final decodedAuthority = _tryDecodeBase64(rawAuthority);
        if (decodedAuthority != null && decodedAuthority.contains('@')) {
          preHashRaw = '$schemePrefix$decodedAuthority$rawTail';
        }
      }
    }

    final sanitized = preHashRaw.replaceAll(' ', '%20');
    final uri = Uri.tryParse(sanitized);
    if (uri != null && uri.scheme.isNotEmpty) {
      Map<String, String> queryMap = const {};
      try {
        queryMap = uri.queryParameters;
      } catch (_) {
        queryMap = _parseQueryManual(sanitized);
      }
      var host = uri.host;
      if (host.startsWith('[') && host.endsWith(']') && host.length > 2) {
        host = host.substring(1, host.length - 1);
      }
      return _ParsedLinkParts(
        scheme: uri.scheme.toLowerCase(),
        userInfo: uri.userInfo,
        host: host,
        port: uri.hasPort ? uri.port : 0,
        query: queryMap,
        fragment: fragment,
      );
    }

    // Manual fallback if host/query contains unencoded characters that reject Uri.tryParse
    final schemeIdx = preHashRaw.indexOf('://');
    if (schemeIdx <= 0) return null;
    final scheme = preHashRaw.substring(0, schemeIdx).toLowerCase();
    final rest = preHashRaw.substring(schemeIdx + 3);
    final qIdx = rest.indexOf('?');
    final authorityAndPath = qIdx >= 0 ? rest.substring(0, qIdx) : rest;
    final slashIdx = authorityAndPath.indexOf('/');
    final authority = slashIdx >= 0
        ? authorityAndPath.substring(0, slashIdx)
        : authorityAndPath;

    final atIdx = authority.lastIndexOf('@');
    final userInfo = atIdx >= 0 ? authority.substring(0, atIdx) : '';
    var hostPort = atIdx >= 0 ? authority.substring(atIdx + 1) : authority;
    var host = '';
    var port = 0;

    if (hostPort.startsWith('[')) {
      final closeBracket = hostPort.indexOf(']');
      if (closeBracket > 1) {
        host = hostPort.substring(1, closeBracket);
        final after = hostPort.substring(closeBracket + 1);
        if (after.startsWith(':')) {
          port = int.tryParse(after.substring(1)) ?? 0;
        }
      }
    } else {
      final colonIdx = hostPort.lastIndexOf(':');
      if (colonIdx > 0) {
        host = hostPort.substring(0, colonIdx);
        port = int.tryParse(hostPort.substring(colonIdx + 1)) ?? 0;
      } else {
        host = hostPort;
      }
    }

    return _ParsedLinkParts(
      scheme: scheme,
      userInfo: userInfo,
      host: host,
      port: port,
      query: qIdx >= 0 ? _parseQueryManual(preHashRaw) : const {},
      fragment: fragment,
    );
  }

  static Map<String, String> _parseQueryManual(String preHash) {
    final qIdx = preHash.indexOf('?');
    if (qIdx < 0 || qIdx == preHash.length - 1) return const {};
    final queryStr = preHash.substring(qIdx + 1);
    final result = <String, String>{};
    for (final part in queryStr.split('&')) {
      if (part.isEmpty) continue;
      final eqIdx = part.indexOf('=');
      if (eqIdx < 0) {
        result[_safeDecodeQueryValue(part)] = '';
      } else {
        final key = _safeDecodeQueryValue(part.substring(0, eqIdx));
        final val = _safeDecodeQueryValue(part.substring(eqIdx + 1));
        if (key.isNotEmpty) {
          result[key] = val;
        }
      }
    }
    return result;
  }

  Map<String, dynamic>? _parseSingleLink(String line) {
    final lower = line.toLowerCase();
    if (lower.startsWith('ss://')) return _parseShadowsocks(line);
    if (lower.startsWith('vmess://')) return _parseVmess(line);
    if (lower.startsWith('vless://')) return _parseVless(line);
    if (lower.startsWith('trojan://')) return _parseTrojan(line);
    if (lower.startsWith('hy2://') || lower.startsWith('hysteria2://')) {
      return _parseHysteria2(line);
    }
    if (lower.startsWith('tuic://')) return _parseTuic(line);
    if (lower.startsWith('wireguard://') || lower.startsWith('wg://')) {
      return _parseWireguard(line);
    }
    return null;
  }

  Map<String, dynamic>? _parseShadowsocks(String link) {
    try {
      final parts = _parseLinkResilient(link);
      if (parts == null) return null;

      String server = parts.host;
      int port = parts.port;
      String userInfo = _safeDecodeComponent(parts.userInfo);

      // Handle legacy `ss://BASE64(method:password@host:port)#name`
      if (server.isNotEmpty && port == 0 && userInfo.isEmpty) {
        final decoded = _tryDecodeBase64(server);
        if (decoded != null && decoded.contains('@')) {
          final atIdx = decoded.lastIndexOf('@');
          userInfo = decoded.substring(0, atIdx);
          final hostPort = decoded.substring(atIdx + 1);
          final colonIdx = hostPort.lastIndexOf(':');
          if (colonIdx > 0) {
            server = hostPort.substring(0, colonIdx);
            port = int.tryParse(hostPort.substring(colonIdx + 1)) ?? 0;
          }
        }
      } else if (!userInfo.contains(':') && userInfo.isNotEmpty) {
        // SIP002 `ss://BASE64(method:password)@host:port#name`
        userInfo = _tryDecodeBase64(userInfo) ?? userInfo;
      }

      final name = parts.fragment.isNotEmpty
          ? parts.fragment
          : (server.isNotEmpty ? 'SS-$server' : 'Shadowsocks');

      final colon = userInfo.indexOf(':');
      if (colon <= 0 || server.isEmpty || port <= 0) return null;
      final cipher = userInfo.substring(0, colon);
      final password = userInfo.substring(colon + 1);

      return {
        'name': name,
        'type': 'ss',
        'server': server,
        'port': port,
        'cipher': cipher,
        'password': password,
        'udp': true,
      };
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _parseVmess(String link) {
    try {
      final payload = link.substring('vmess://'.length).trim();
      if (payload.contains('?') || payload.contains('@')) {
        return _parseVShareUri(link, 'vmess');
      }
      final decoded = _tryDecodeBase64(payload);
      if (decoded == null) {
        // Fallback: Xray VMessAEAD / Shadowrocket URI (`vmess://uuid@host:port?...`)
        return _parseVShareUri(link, 'vmess');
      }
      final json = jsonDecode(decoded);
      if (json is! Map<String, dynamic>) {
        return _parseVShareUri(link, 'vmess');
      }

      final server = json['add']?.toString() ?? '';
      final port = int.tryParse(json['port']?.toString() ?? '') ?? 0;
      final uuid = json['id']?.toString() ?? '';
      if (server.isEmpty || port <= 0 || uuid.isEmpty) return null;

      final name = (json['ps']?.toString().trim().isNotEmpty == true)
          ? json['ps'].toString().trim()
          : 'VMess-$server';
      final tls = json['tls']?.toString().toLowerCase() == 'tls';
      final net = json['net']?.toString().toLowerCase() ?? 'tcp';

      final node = <String, dynamic>{
        'name': name,
        'type': 'vmess',
        'server': server,
        'port': port,
        'uuid': uuid,
        'alterId': int.tryParse(json['aid']?.toString() ?? '0') ?? 0,
        'cipher': (json['scy']?.toString().isNotEmpty == true)
            ? json['scy'].toString()
            : 'auto',
        'udp': true,
        'tls': tls,
      };

      final sni = json['sni']?.toString();
      if (sni != null && sni.isNotEmpty) {
        node['servername'] = sni;
      }

      if (net == 'ws') {
        node['network'] = 'ws';
        final wsOpts = <String, dynamic>{};
        final path = json['path']?.toString();
        final host = json['host']?.toString();
        if (path != null && path.isNotEmpty) wsOpts['path'] = path;
        if (host != null && host.isNotEmpty) {
          wsOpts['headers'] = {'Host': host};
        }
        if (wsOpts.isNotEmpty) node['ws-opts'] = wsOpts;
      } else if (net == 'grpc') {
        node['network'] = 'grpc';
        final serviceName = json['path']?.toString();
        if (serviceName != null && serviceName.isNotEmpty) {
          node['grpc-opts'] = {'grpc-service-name': serviceName};
        }
      }

      return node;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _parseVless(String link) =>
      _parseVShareUri(link, 'vless');

  /// Parses Xray/mihomo standard `vless://` (or AEAD `vmess://`) share URIs,
  /// matching `mihomo/common/convert/v.go` (`handleVShareLink` + `parseXHTTPExtra`).
  Map<String, dynamic>? _parseVShareUri(String link, String scheme) {
    try {
      var parts = _parseLinkResilient(link);
      if (parts == null) return null;

      // Support non-standard Base64 authority: vless://BASE64(uuid@host:port)?...#name
      if (parts.userInfo.isEmpty && parts.host.isNotEmpty) {
        final decodedAuth = _tryDecodeBase64(parts.host);
        if (decodedAuth != null && decodedAuth.contains('@')) {
          final rebuilt = StringBuffer('$scheme://$decodedAuth');
          if (parts.query.isNotEmpty) {
            rebuilt.write('?');
            rebuilt.write(
              parts.query.entries
                  .map(
                    (e) =>
                        '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
                  )
                  .join('&'),
            );
          }
          if (parts.fragment.isNotEmpty) {
            rebuilt.write('#${parts.fragment}');
          }
          parts = _parseLinkResilient(rebuilt.toString()) ?? parts;
        }
      }

      final q = parts.query;
      final server = parts.host;
      final rawUserInfo = _safeDecodeComponent(parts.userInfo).trim();
      String userPrefix = '';
      String uuid = rawUserInfo;
      final userColon = rawUserInfo.indexOf(':');
      if (userColon >= 0) {
        // Handle Shadowrocket `auto:<uuid>` or `none:<uuid>` userInfo prefix
        userPrefix = rawUserInfo.substring(0, userColon).trim();
        uuid = rawUserInfo.substring(userColon + 1).trim();
      }
      final security = (q['security'] ?? '').trim().toLowerCase();
      final hasRealityKey = (q['pbk'] ?? '').trim().isNotEmpty;
      final isTls = security == 'tls' ||
          security == 'xtls' ||
          security == 'reality' ||
          hasRealityKey ||
          _isTruthyFlag(q['tls']);
      final port = parts.port > 0 ? parts.port : (isTls ? 443 : 80);

      if (server.isEmpty || port <= 0 || uuid.isEmpty) return null;

      final remark = (q['remarks'] ?? '').trim();
      final name = parts.fragment.isNotEmpty
          ? parts.fragment
          : (remark.isNotEmpty ? remark : '${scheme.toUpperCase()}-$server');

      final udpParam = (q['udp'] ?? '').trim().toLowerCase();
      final udpEnabled = udpParam != '0' && udpParam != 'false';

      final node = <String, dynamic>{
        'name': name,
        'type': scheme,
        'server': server,
        'port': port,
        'uuid': uuid,
        'udp': udpEnabled,
      };

      if (scheme == 'vmess') {
        node['alterId'] = 0;
        node['cipher'] = (q['encryption'] ?? '').isNotEmpty
            ? q['encryption']
            : (userPrefix.isNotEmpty ? userPrefix : 'auto');
      } else {
        final encryption = (q['encryption'] ?? '').trim();
        if (encryption.isNotEmpty && encryption != 'none') {
          node['encryption'] = encryption;
        }
        var flow = (q['flow'] ?? '').trim().toLowerCase();
        // Shadowrocket encodes xtls-rprx-vision as `xtls=2`
        if (flow.isEmpty && (q['xtls'] ?? '').trim() == '2') {
          flow = 'xtls-rprx-vision';
        }
        if (flow.isNotEmpty) {
          node['flow'] = flow;
        }
      }

      switch ((q['packetEncoding'] ?? '').trim().toLowerCase()) {
        case 'none':
          break;
        case 'packet':
        case 'packetaddr':
          node['packet-addr'] = true;
          break;
        default:
          node['xudp'] = true;
          break;
      }

      if (isTls) {
        node['tls'] = true;
        final fp = (q['fp'] ?? '').trim();
        // mihomo requires client-fingerprint for Reality / uTLS; defaults to chrome when omitted
        node['client-fingerprint'] = fp.isNotEmpty ? fp : 'chrome';

        final alpn = (q['alpn'] ?? '').trim();
        if (alpn.isNotEmpty) {
          final list = alpn
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (list.isNotEmpty) node['alpn'] = list;
        }
        final pcs = (q['pcs'] ?? '').trim();
        if (pcs.isNotEmpty) {
          node['fingerprint'] = pcs;
        }
      }

      final sni = (q['sni'] ?? q['peer'] ?? '').trim();
      if (sni.isNotEmpty) {
        node['servername'] = sni;
      }

      if (_isTruthyFlag(q['allowInsecure']) || _isTruthyFlag(q['insecure'])) {
        node['skip-cert-verify'] = true;
      }

      final pbk = (q['pbk'] ?? '').trim();
      if (pbk.isNotEmpty) {
        final realityOpts = <String, dynamic>{
          'public-key': pbk,
          'short-id': (q['sid'] ?? '').trim(),
        };
        final mlkem = (q['support-x25519mlkem768'] ?? '').trim().toLowerCase();
        if (mlkem == 'true' || mlkem == 'false') {
          realityOpts['support-x25519mlkem768'] = mlkem == 'true';
        }
        node['reality-opts'] = realityOpts;
      }

      var network = (q['type'] ?? q['obfs'] ?? 'tcp').trim().toLowerCase();
      if (network.isEmpty || network == 'raw' || network == 'none') {
        network = 'tcp';
      } else if (network == 'websocket') {
        network = 'ws';
      } else if (network == 'splithttp') {
        network = 'xhttp';
      }
      final headerType = (q['headerType'] ?? '').trim().toLowerCase();
      if (network == 'tcp' && headerType == 'http') {
        network = 'http';
      } else if (network == 'http') {
        network = 'h2';
      }
      final hostParam = (q['host'] ?? q['obfsParam'] ?? '').trim();

      switch (network) {
        case 'tcp':
          node['network'] = 'tcp';
          break;

        case 'http':
          node['network'] = 'http';
          final httpOpts = <String, dynamic>{
            'path': [(q['path'] ?? '').isNotEmpty ? q['path']! : '/'],
          };
          final headers = <String, dynamic>{};
          if (hostParam.isNotEmpty) {
            headers['Host'] = [hostParam];
          }
          if (headers.isNotEmpty) {
            httpOpts['headers'] = headers;
          }
          final method = (q['method'] ?? '').trim();
          if (method.isNotEmpty) {
            httpOpts['method'] = method;
          }
          node['http-opts'] = httpOpts;
          break;

        case 'h2':
          node['network'] = 'h2';
          final h2Opts = <String, dynamic>{
            'path': (q['path'] ?? '').isNotEmpty ? q['path']! : '/',
          };
          if (hostParam.isNotEmpty) {
            h2Opts['host'] = [hostParam];
          }
          node['h2-opts'] = h2Opts;
          break;

        case 'ws':
        case 'httpupgrade':
          node['network'] = 'ws';
          final wsOpts = <String, dynamic>{};
          var rawPath = (q['path'] ?? '').trim();
          int? earlyData = int.tryParse((q['ed'] ?? '').trim());

          // Extract `?ed=<N>` or `&ed=<N>` embedded directly inside WS path (common V2Ray/Xray pattern)
          if (rawPath.isNotEmpty) {
            final edMatch =
                RegExp(r'([?&])ed=(\d+)').firstMatch(rawPath);
            if (edMatch != null) {
              earlyData ??= int.tryParse(edMatch.group(2) ?? '');
              rawPath = rawPath.replaceFirst(edMatch.group(0)!, edMatch.group(1) == '?' ? '?' : '');
              if (rawPath.endsWith('?') || rawPath.endsWith('&')) {
                rawPath = rawPath.substring(0, rawPath.length - 1);
              }
              if (rawPath.isEmpty) rawPath = '/';
            }
            wsOpts['path'] = rawPath;
          }

          if (hostParam.isNotEmpty) {
            wsOpts['headers'] = {'Host': hostParam};
          }

          if (network == 'httpupgrade') {
            wsOpts['v2ray-http-upgrade'] = true;
            if (earlyData != null) {
              wsOpts['v2ray-http-upgrade-fast-open'] = true;
            }
          } else if (earlyData != null) {
            wsOpts['max-early-data'] = earlyData;
            wsOpts['early-data-header-name'] = (q['eh'] ?? '').trim().isNotEmpty
                ? q['eh']!.trim()
                : 'Sec-WebSocket-Protocol';
          }
          if ((q['eh'] ?? '').trim().isNotEmpty &&
              network == 'httpupgrade') {
            wsOpts['early-data-header-name'] = q['eh']!.trim();
          }

          if (wsOpts.isNotEmpty) {
            node['ws-opts'] = wsOpts;
          }
          break;

        case 'grpc':
          node['network'] = 'grpc';
          final serviceName =
              (q['serviceName'] ?? q['path'] ?? '').trim();
          if (serviceName.isNotEmpty) {
            node['grpc-opts'] = {'grpc-service-name': serviceName};
          }
          break;

        case 'xhttp':
          node['network'] = 'xhttp';
          final xhttpOpts = <String, dynamic>{};
          if ((q['path'] ?? '').trim().isNotEmpty) {
            xhttpOpts['path'] = q['path']!.trim();
          }
          if ((q['host'] ?? '').trim().isNotEmpty) {
            xhttpOpts['host'] = q['host']!.trim();
          }
          if ((q['mode'] ?? '').trim().isNotEmpty) {
            xhttpOpts['mode'] = q['mode']!.trim();
          }
          final extraRaw = (q['extra'] ?? '').trim();
          if (extraRaw.isNotEmpty) {
            _parseXhttpExtra(extraRaw, xhttpOpts);
          }
          if (xhttpOpts.isNotEmpty) {
            node['xhttp-opts'] = xhttpOpts;
          }
          break;
      }

      return node;
    } catch (_) {
      return null;
    }
  }

  void _parseXhttpExtra(String extraRaw, Map<String, dynamic> opts) {
    try {
      final extra = jsonDecode(extraRaw);
      if (extra is! Map<String, dynamic>) return;

      Map<String, dynamic> xmuxToReuse(Map<String, dynamic> xmux) {
        final reuse = <String, dynamic>{};
        void setStrOrNum(String src, String dst) {
          final v = xmux[src];
          if (v is String && v.isNotEmpty) {
            reuse[dst] = v;
          } else if (v is num) {
            reuse[dst] = v.toInt().toString();
          }
        }

        setStrOrNum('maxConnections', 'max-connections');
        setStrOrNum('maxConcurrency', 'max-concurrency');
        setStrOrNum('cMaxReuseTimes', 'c-max-reuse-times');
        setStrOrNum('hMaxRequestTimes', 'h-max-request-times');
        setStrOrNum('hMaxReusableSecs', 'h-max-reusable-secs');
        final keepAlive = xmux['hKeepAlivePeriod'];
        if (keepAlive is num) {
          reuse['h-keep-alive-period'] = keepAlive.toInt();
        }
        return reuse;
      }

      if (extra['headers'] is Map && (extra['headers'] as Map).isNotEmpty) {
        opts['headers'] = Map<String, dynamic>.from(extra['headers'] as Map);
      }
      if (extra['noGRPCHeader'] == true) {
        opts['no-grpc-header'] = true;
      }
      void copyStr(String src, String dst) {
        final v = extra[src];
        if (v is String && v.isNotEmpty) opts[dst] = v;
      }

      copyStr('xPaddingBytes', 'x-padding-bytes');
      if (extra['xPaddingObfsMode'] is bool) {
        opts['x-padding-obfs-mode'] = extra['xPaddingObfsMode'];
      }
      copyStr('xPaddingKey', 'x-padding-key');
      copyStr('xPaddingHeader', 'x-padding-header');
      copyStr('xPaddingPlacement', 'x-padding-placement');
      copyStr('xPaddingMethod', 'x-padding-method');
      copyStr('uplinkHTTPMethod', 'uplink-http-method');
      copyStr('sessionIDPlacement', 'session-placement');
      opts.putIfAbsent('session-placement', () => extra['sessionPlacement']);
      if (opts['session-placement'] == null ||
          opts['session-placement'] == '') {
        opts.remove('session-placement');
      }
      copyStr('sessionIDKey', 'session-key');
      if (!opts.containsKey('session-key')) {
        copyStr('sessionKey', 'session-key');
      }
      copyStr('sessionIDTable', 'session-table');
      final sessionLen = extra['sessionIDLength'];
      if (sessionLen is String && sessionLen.isNotEmpty) {
        opts['session-length'] = sessionLen;
      } else if (sessionLen is num) {
        opts['session-length'] = sessionLen.toInt().toString();
      }
      copyStr('seqPlacement', 'seq-placement');
      copyStr('seqKey', 'seq-key');
      copyStr('uplinkDataPlacement', 'uplink-data-placement');
      copyStr('uplinkDataKey', 'uplink-data-key');

      if (extra['uplinkChunkSize'] is num) {
        opts['uplink-chunk-size'] = (extra['uplinkChunkSize'] as num).toInt();
      }
      if (extra['scMaxEachPostBytes'] is num) {
        opts['sc-max-each-post-bytes'] =
            (extra['scMaxEachPostBytes'] as num).toInt();
      }
      if (extra['scMinPostsIntervalMs'] is num) {
        opts['sc-min-posts-interval-ms'] =
            (extra['scMinPostsIntervalMs'] as num).toInt();
      }
      if (extra['xmux'] is Map) {
        final reuse =
            xmuxToReuse(Map<String, dynamic>.from(extra['xmux'] as Map));
        if (reuse.isNotEmpty) opts['reuse-settings'] = reuse;
      }
      if (extra['downloadSettings'] is Map) {
        final dsRaw =
            Map<String, dynamic>.from(extra['downloadSettings'] as Map);
        final ds = <String, dynamic>{};
        if (dsRaw['address'] is String &&
            (dsRaw['address'] as String).isNotEmpty) {
          ds['server'] = dsRaw['address'];
        }
        if (dsRaw['port'] is num) {
          ds['port'] = (dsRaw['port'] as num).toInt();
        }
        final dsSec = (dsRaw['security']?.toString() ?? '').toLowerCase();
        if (dsSec == 'tls' || dsSec == 'reality') {
          ds['tls'] = true;
          if (dsRaw['tlsSettings'] is Map) {
            final t = Map<String, dynamic>.from(dsRaw['tlsSettings'] as Map);
            if (t['serverName'] is String &&
                (t['serverName'] as String).isNotEmpty) {
              ds['servername'] = t['serverName'];
            }
            if (t['fingerprint'] is String &&
                (t['fingerprint'] as String).isNotEmpty) {
              ds['client-fingerprint'] = t['fingerprint'];
            }
            if (t['alpn'] is List && (t['alpn'] as List).isNotEmpty) {
              ds['alpn'] = (t['alpn'] as List).map((e) => e.toString()).toList();
            }
            if (t['allowInsecure'] == true) {
              ds['skip-cert-verify'] = true;
            }
          }
          if (dsSec == 'reality' && dsRaw['realitySettings'] is Map) {
            final r =
                Map<String, dynamic>.from(dsRaw['realitySettings'] as Map);
            final ro = <String, dynamic>{};
            if (r['publicKey'] is String &&
                (r['publicKey'] as String).isNotEmpty) {
              ro['public-key'] = r['publicKey'];
            }
            if (r['shortId'] is String && (r['shortId'] as String).isNotEmpty) {
              ro['short-id'] = r['shortId'];
            }
            if (ro.isNotEmpty) ds['reality-opts'] = ro;
          }
        }
        if (dsRaw['xhttpSettings'] is Map) {
          final xh = Map<String, dynamic>.from(dsRaw['xhttpSettings'] as Map);
          if (xh['path'] is String && (xh['path'] as String).isNotEmpty) {
            ds['path'] = xh['path'];
          }
          if (xh['host'] is String && (xh['host'] as String).isNotEmpty) {
            ds['host'] = xh['host'];
          }
          if (xh['headers'] is Map && (xh['headers'] as Map).isNotEmpty) {
            ds['headers'] = Map<String, dynamic>.from(xh['headers'] as Map);
          }
          if (xh['extra'] is Map && (xh['extra'] as Map)['xmux'] is Map) {
            final reuse = xmuxToReuse(
              Map<String, dynamic>.from((xh['extra'] as Map)['xmux'] as Map),
            );
            if (reuse.isNotEmpty) ds['reuse-settings'] = reuse;
          }
        }
        if (ds.isNotEmpty) opts['download-settings'] = ds;
      }
    } catch (_) {
      // Ignore malformed extra JSON
    }
  }

  Map<String, dynamic>? _parseTrojan(String link) {
    try {
      final parts = _parseLinkResilient(link);
      if (parts == null) return null;
      final server = parts.host;
      final port = parts.port > 0 ? parts.port : 443;
      final password = _safeDecodeComponent(parts.userInfo);
      if (server.isEmpty || port <= 0 || password.isEmpty) return null;

      final q = parts.query;
      final name = parts.fragment.isNotEmpty ? parts.fragment : 'Trojan-$server';
      final network = (q['type'] ?? 'tcp').toLowerCase();

      final node = <String, dynamic>{
        'name': name,
        'type': 'trojan',
        'server': server,
        'port': port,
        'password': password,
        'udp': true,
      };

      if ((q['sni'] ?? '').isNotEmpty) node['sni'] = q['sni'];
      if (_isTruthyFlag(q['allowInsecure']) || _isTruthyFlag(q['insecure'])) {
        node['skip-cert-verify'] = true;
      }
      if (network == 'ws') {
        node['network'] = 'ws';
        final wsOpts = <String, dynamic>{};
        if ((q['path'] ?? '').isNotEmpty) wsOpts['path'] = q['path'];
        if ((q['host'] ?? '').isNotEmpty) {
          wsOpts['headers'] = {'Host': q['host']};
        }
        if (wsOpts.isNotEmpty) node['ws-opts'] = wsOpts;
      } else if (network == 'grpc') {
        node['network'] = 'grpc';
        if ((q['serviceName'] ?? '').isNotEmpty) {
          node['grpc-opts'] = {'grpc-service-name': q['serviceName']};
        }
      }
      return node;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _parseHysteria2(String link) {
    try {
      final parts = _parseLinkResilient(link);
      if (parts == null) return null;
      final server = parts.host;
      final port = parts.port > 0 ? parts.port : 443;
      final password = _safeDecodeComponent(parts.userInfo);
      if (server.isEmpty || password.isEmpty) return null;

      final q = parts.query;
      final name = parts.fragment.isNotEmpty ? parts.fragment : 'HY2-$server';

      final node = <String, dynamic>{
        'name': name,
        'type': 'hysteria2',
        'server': server,
        'port': port,
        'password': password,
        'udp': true,
      };

      if ((q['sni'] ?? '').isNotEmpty) node['sni'] = q['sni'];
      if ((q['obfs'] ?? '').isNotEmpty) node['obfs'] = q['obfs'];
      if ((q['obfs-password'] ?? '').isNotEmpty) {
        node['obfs-password'] = q['obfs-password'];
      }
      if (_isTruthyFlag(q['insecure']) || _isTruthyFlag(q['allowInsecure'])) {
        node['skip-cert-verify'] = true;
      }
      return node;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _parseTuic(String link) {
    try {
      final parts = _parseLinkResilient(link);
      if (parts == null) return null;
      final server = parts.host;
      final port = parts.port > 0 ? parts.port : 443;
      final auth = _safeDecodeComponent(parts.userInfo);
      if (server.isEmpty || auth.isEmpty) return null;

      final q = parts.query;
      final name = parts.fragment.isNotEmpty ? parts.fragment : 'TUIC-$server';
      final node = <String, dynamic>{
        'name': name,
        'type': 'tuic',
        'server': server,
        'port': port,
        'udp': true,
      };

      final colonIdx = auth.indexOf(':');
      if (colonIdx > 0) {
        final uuid = auth.substring(0, colonIdx);
        final password = auth.substring(colonIdx + 1);
        if (uuid.isEmpty) return null;
        node['uuid'] = uuid;
        if (password.isNotEmpty) node['password'] = password;
      } else {
        node['token'] = auth;
      }

      if ((q['sni'] ?? '').isNotEmpty) node['sni'] = q['sni'];
      final rawAlpn = q['alpn'] ?? '';
      if (rawAlpn.isNotEmpty) {
        final alpn = rawAlpn
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (alpn.isNotEmpty) node['alpn'] = alpn;
      }
      final cc = q['congestion_control'] ??
          q['congestion-controller'] ??
          q['cc'] ??
          '';
      if (cc.isNotEmpty) node['congestion-controller'] = cc;
      final relayMode = q['udp_relay_mode'] ?? q['udp-relay-mode'] ?? '';
      if (relayMode.isNotEmpty) node['udp-relay-mode'] = relayMode;
      if (_isTruthyFlag(q['reduce_rtt'] ?? q['reduce-rtt'])) {
        node['reduce-rtt'] = true;
      }
      if (_isTruthyFlag(q['disable_sni'] ?? q['disable-sni'])) {
        node['disable-sni'] = true;
      }
      if (_isTruthyFlag(
        q['allow_insecure'] ?? q['allowInsecure'] ?? q['insecure'],
      )) {
        node['skip-cert-verify'] = true;
      }
      return node;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _parseWireguard(String link) {
    try {
      final parts = _parseLinkResilient(link);
      if (parts == null) return null;
      final server = parts.host;
      final port = parts.port > 0 ? parts.port : 51820;
      final privateKey = _safeDecodeComponent(parts.userInfo);
      final q = parts.query;
      final publicKey = q['publickey'] ?? q['public-key'] ?? q['pk'] ?? '';
      if (server.isEmpty || privateKey.isEmpty || publicKey.isEmpty) {
        return null;
      }

      final name = parts.fragment.isNotEmpty ? parts.fragment : 'WG-$server';
      final node = <String, dynamic>{
        'name': name,
        'type': 'wireguard',
        'server': server,
        'port': port,
        'private-key': privateKey,
        'public-key': publicKey,
        'udp': true,
      };

      final rawAddr = q['address'] ??
          q['local_address'] ??
          q['local-address'] ??
          q['ip'] ??
          '';
      if (rawAddr.isNotEmpty) {
        for (final item in rawAddr.split(',')) {
          final addr = item.trim();
          if (addr.isEmpty) continue;
          if (addr.contains(':')) {
            node.putIfAbsent('ipv6', () => addr);
          } else {
            node.putIfAbsent('ip', () => addr);
          }
        }
      }
      if ((q['ipv6'] ?? '').isNotEmpty) {
        node['ipv6'] = q['ipv6']!.trim();
      }

      final psk = q['presharedkey'] ?? q['pre-shared-key'] ?? q['psk'] ?? '';
      if (psk.isNotEmpty) node['pre-shared-key'] = psk;

      final mtu = int.tryParse(q['mtu'] ?? '');
      if (mtu != null && mtu > 0) node['mtu'] = mtu;

      final rawReserved = q['reserved'] ?? '';
      if (rawReserved.isNotEmpty) {
        final bytes = rawReserved
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>()
            .where((b) => b >= 0 && b <= 255)
            .toList();
        if (bytes.length == 3) {
          node['reserved'] = bytes;
        }
      }
      return node;
    } catch (_) {
      return null;
    }
  }

  static String? _tryDecodeBase64Static(String input) {
    final cleaned = input.replaceAll(RegExp(r'\s+'), '');
    if (cleaned.length < 8) return null;
    try {
      final normalized = base64Url.normalize(
        cleaned.replaceAll('+', '-').replaceAll('/', '_'),
      );
      return utf8.decode(base64Url.decode(normalized), allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  String? _tryDecodeBase64(String input) => _tryDecodeBase64Static(input);

  String _buildClashYaml(List<Map<String, dynamic>> proxies, {bool isEn = false}) {
    final selectGroup = isEn ? 'Proxy Select' : '节点选择';
    final autoGroup = isEn ? 'Auto Select' : '自动选择';
    final buf = StringBuffer();
    buf.writeln('mixed-port: 7890');
    buf.writeln('allow-lan: false');
    buf.writeln('mode: rule');
    buf.writeln('log-level: info');
    buf.writeln('proxies:');
    for (final proxy in proxies) {
      buf.writeln('  - ${jsonEncode(proxy)}');
    }
    buf.writeln('proxy-groups:');
    buf.writeln('  - name: "$selectGroup"');
    buf.writeln('    type: select');
    buf.writeln('    proxies:');
    buf.writeln('      - "$autoGroup"');
    for (final proxy in proxies) {
      buf.writeln('      - ${jsonEncode(proxy['name'])}');
    }
    buf.writeln('      - DIRECT');
    buf.writeln('  - name: "$autoGroup"');
    buf.writeln('    type: url-test');
    buf.writeln('    url: http://www.gstatic.com/generate_204');
    buf.writeln('    interval: 300');
    buf.writeln('    proxies:');
    for (final proxy in proxies) {
      buf.writeln('      - ${jsonEncode(proxy['name'])}');
    }
    buf.writeln('rules:');
    buf.writeln('  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve');
    buf.writeln('  - IP-CIDR,10.0.0.0/8,DIRECT,no-resolve');
    buf.writeln('  - IP-CIDR,172.16.0.0/12,DIRECT,no-resolve');
    buf.writeln('  - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve');
    buf.writeln('  - MATCH,$selectGroup');
    return buf.toString();
  }
}
