import Foundation

public struct MihomoVersion: Codable, Equatable, Sendable {
    public let version: String
    public let meta: Bool

    public init(version: String, meta: Bool = true) {
        self.version = version
        self.meta = meta
    }

    private enum CodingKeys: String, CodingKey {
        case version, meta
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try c.decodeIfPresent(String.self, forKey: .version) ?? "unknown"
        self.meta = try c.decodeIfPresent(Bool.self, forKey: .meta) ?? true
    }
}

public struct MihomoAPIError: LocalizedError, Sendable {
    public let statusCode: Int?
    public let message: String

    public init(message: String, statusCode: Int? = nil) {
        self.message = message
        self.statusCode = statusCode
    }

    public var errorDescription: String? {
        if let statusCode {
            return "MihomoAPIError(\(statusCode)): \(message)"
        }
        return message
    }
}

public final class MihomoAPIClient: @unchecked Sendable {
    public let baseURL: String
    private let secret: String
    private let session: URLSession

    public init(baseURL: String, secret: String, session: URLSession? = nil) {
        self.baseURL = Self.normalizeBaseURL(baseURL)
        self.secret = secret
        if let session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.default
            cfg.timeoutIntervalForRequest = 10
            cfg.timeoutIntervalForResource = 20
            self.session = URLSession(configuration: cfg)
        }
    }

    public static func normalizeBaseURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
            trimmed = "http://\(trimmed)"
        }
        if trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    public func buildWebSocketURL(path: String, queryParameters: [String: String] = [:]) -> URL? {
        guard var components = URLComponents(string: "\(baseURL)\(path)") else {
            return nil
        }
        components.scheme = (components.scheme == "https") ? "wss" : "ws"
        var items = queryParameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        if !secret.isEmpty {
            items.append(URLQueryItem(name: "token", value: secret))
        }
        components.queryItems = items.isEmpty ? nil : items
        return components.url
    }

    // MARK: - Core Endpoints

    public func getVersion() async throws -> MihomoVersion {
        let data = try await request(path: "/version", method: "GET")
        return try JSONDecoder().decode(MihomoVersion.self, from: data)
    }

    public func patchConfigs(_ patch: [String: Any]) async throws {
        let body = try JSONSerialization.data(withJSONObject: patch)
        _ = try await request(path: "/configs", method: "PATCH", body: body)
    }

    public func setMode(_ mode: ProxyMode) async throws {
        try await patchConfigs(["mode": mode.apiValue])
    }

    public func reloadConfig(path: String, force: Bool = true) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["path": path])
        _ = try await request(
            path: "/configs",
            query: [URLQueryItem(name: "force", value: force ? "true" : "false")],
            method: "PUT",
            body: body
        )
    }

    public func getProxies() async throws -> [String: ProxyNode] {
        struct ProxiesEnvelope: Decodable {
            let proxies: [String: ProxyNode]?
        }
        let data = try await request(path: "/proxies", method: "GET")
        let env = try JSONDecoder().decode(ProxiesEnvelope.self, from: data)
        guard let raw = env.proxies else { return [:] }
        var normalized: [String: ProxyNode] = [:]
        normalized.reserveCapacity(raw.count)
        for (key, node) in raw {
            if node.name.isEmpty {
                normalized[key] = ProxyNode(
                    name: key,
                    type: node.type,
                    udp: node.udp,
                    server: node.server,
                    port: node.port,
                    now: node.now,
                    all: node.all,
                    history: node.history,
                    hidden: node.hidden,
                    icon: node.icon,
                    fixed: node.fixed
                )
            } else {
                normalized[key] = node
            }
        }
        return normalized
    }

    public func selectProxy(groupName: String, proxyName: String) async throws {
        let encoded = encodePathSegment(groupName)
        let body = try JSONSerialization.data(withJSONObject: ["name": proxyName])
        _ = try await request(path: "/proxies/\(encoded)", method: "PUT", body: body)
    }

    public func unfixProxy(groupName: String) async throws {
        let encoded = encodePathSegment(groupName)
        _ = try await request(path: "/proxies/\(encoded)", method: "DELETE")
    }

    public func testProxyDelay(proxyName: String, url: String, timeoutMs: Int = 5000) async -> Int {
        let encoded = encodePathSegment(proxyName)
        do {
            let data = try await request(
                path: "/proxies/\(encoded)/delay",
                query: [
                    URLQueryItem(name: "url", value: url),
                    URLQueryItem(name: "timeout", value: String(timeoutMs)),
                ],
                method: "GET",
                timeoutInterval: TimeInterval(timeoutMs) / 1000.0 + 3.0
            )
            struct DelayRes: Decodable { let delay: Int? }
            let delay = (try? JSONDecoder().decode(DelayRes.self, from: data))?.delay ?? 0
            return delay > 0 ? delay : -1
        } catch {
            return -1
        }
    }

    public func testGroupDelay(groupName: String, url: String, timeoutMs: Int = 5000) async throws -> [String: Int] {
        let encoded = encodePathSegment(groupName)
        let data = try await request(
            path: "/group/\(encoded)/delay",
            query: [
                URLQueryItem(name: "url", value: url),
                URLQueryItem(name: "timeout", value: String(timeoutMs)),
            ],
            method: "GET",
            timeoutInterval: TimeInterval(timeoutMs) / 1000.0 + 5.0
        )
        let decoded = try JSONDecoder().decode([String: Int].self, from: data)
        return decoded
    }

    public func getConnections() async throws -> ConnectionSnapshot {
        let data = try await request(path: "/connections", method: "GET")
        return try JSONDecoder().decode(ConnectionSnapshot.self, from: data)
    }

    public func closeConnection(id: String) async throws {
        let encoded = encodePathSegment(id)
        _ = try await request(path: "/connections/\(encoded)", method: "DELETE")
    }

    public func closeAllConnections() async throws {
        _ = try await request(path: "/connections", method: "DELETE")
    }

    public func getRules() async throws -> [RoutingRuleItem] {
        struct RulesEnvelope: Decodable {
            let rules: [RoutingRuleItem]?
        }
        let data = try await request(path: "/rules", method: "GET")
        return try JSONDecoder().decode(RulesEnvelope.self, from: data).rules ?? []
    }

    public func getRuleProviders() async throws -> [RuleProviderItem] {
        struct ProviderRaw: Decodable {
            let behavior: String?
            let vehicleType: String?
            let ruleCount: Int?
            let format: String?
            let updatedAt: String?
        }
        struct Envelope: Decodable {
            let providers: [String: ProviderRaw]?
        }
        let data = try await request(path: "/providers/rules", method: "GET")
        let env = try JSONDecoder().decode(Envelope.self, from: data)
        guard let map = env.providers else { return [] }
        return map.map { key, raw in
            let date = raw.updatedAt.flatMap { PomeloDateParser.parseISO8601($0) }
            return RuleProviderItem(
                name: key,
                behavior: raw.behavior ?? "",
                vehicleType: raw.vehicleType ?? "",
                ruleCount: raw.ruleCount ?? 0,
                format: raw.format,
                updatedAt: date
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func updateRuleProvider(name: String) async throws {
        let encoded = encodePathSegment(name)
        _ = try await request(path: "/providers/rules/\(encoded)", method: "PUT", timeoutInterval: 25)
    }

    public func updateGeoDatabases() async throws {
        _ = try await request(path: "/configs/geo", method: "POST", timeoutInterval: 45)
    }

    // MARK: - Streaming WebSockets

    public func watchTraffic() -> AsyncStream<TrafficSample> {
        watchWebSocket(path: "/traffic") { data in
            try? JSONDecoder().decode(TrafficSample.self, from: data)
        }
    }

    public func watchConnections(intervalMs: Int = 1000) -> AsyncStream<ConnectionSnapshot> {
        watchWebSocket(path: "/connections", queryParameters: ["interval": String(intervalMs)]) { data in
            try? JSONDecoder().decode(ConnectionSnapshot.self, from: data)
        }
    }

    public func watchLogs(level: MihomoLogLevel = .info) -> AsyncStream<LogEntry> {
        watchWebSocket(path: "/logs", queryParameters: ["level": level.apiValue]) { data in
            struct RawLog: Decodable {
                let type: String?
                let payload: String?
            }
            guard let raw = try? JSONDecoder().decode(RawLog.self, from: data) else {
                return nil
            }
            return LogEntry(
                type: raw.type ?? "info",
                payload: raw.payload ?? "",
                timestamp: Date()
            )
        }
    }

    private func watchWebSocket<T: Sendable>(
        path: String,
        queryParameters: [String: String] = [:],
        decode: @escaping @Sendable (Data) -> T?
    ) -> AsyncStream<T> {
        AsyncStream { continuation in
            let task = Task {
                var retryDelayNs: UInt64 = 1_000_000_000
                let maxDelayNs: UInt64 = 5_000_000_000

                while !Task.isCancelled {
                    guard let wsURL = self.buildWebSocketURL(path: path, queryParameters: queryParameters) else {
                        break
                    }
                    let socketTask = self.session.webSocketTask(with: wsURL)
                    socketTask.resume()

                    while !Task.isCancelled {
                        do {
                            let message = try await socketTask.receive()
                            retryDelayNs = 1_000_000_000
                            let payloadData: Data?
                            switch message {
                            case .string(let str):
                                payloadData = str.data(using: .utf8)
                            case .data(let rawData):
                                payloadData = rawData
                            @unknown default:
                                payloadData = nil
                            }
                            if let payloadData, let value = decode(payloadData) {
                                continuation.yield(value)
                            }
                        } catch {
                            socketTask.cancel(with: .goingAway, reason: nil)
                            break
                        }
                    }

                    if Task.isCancelled { break }
                    try? await Task.sleep(nanoseconds: retryDelayNs)
                    retryDelayNs = min(retryDelayNs * 2, maxDelayNs)
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - HTTP helper

    private func encodePathSegment(_ raw: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }

    private func request(
        path: String,
        query: [URLQueryItem] = [],
        method: String,
        body: Data? = nil,
        timeoutInterval: TimeInterval = 12
    ) async throws -> Data {
        guard var components = URLComponents(string: "\(baseURL)\(path)") else {
            throw MihomoAPIError(message: "Invalid URL: \(baseURL)\(path)")
        }
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw MihomoAPIError(message: "Failed to build URL components")
        }

        var req = URLRequest(url: url, timeoutInterval: timeoutInterval)
        req.httpMethod = method
        if !secret.isEmpty {
            req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw MihomoAPIError(message: "Invalid non-HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            throw MihomoAPIError(
                message: bodyText.isEmpty ? HTTPURLResponse.localizedString(forStatusCode: http.statusCode) : bodyText,
                statusCode: http.statusCode
            )
        }
        return data
    }
}
