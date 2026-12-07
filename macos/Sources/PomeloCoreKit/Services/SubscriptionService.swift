import Foundation

public struct SubscriptionImportError: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) {
        self.message = message
    }
    public var errorDescription: String? { message }
}

public struct ParsedDeepLink: Equatable, Sendable {
    public let subscriptionURL: String
    public let customName: String?

    public init(subscriptionURL: String, customName: String?) {
        self.subscriptionURL = subscriptionURL
        self.customName = customName
    }
}

public final class SubscriptionService: @unchecked Sendable {
    private let storage: PomeloStorage
    private let coreManager: CoreProcessManager
    private let session: URLSession

    public init(
        storage: PomeloStorage,
        coreManager: CoreProcessManager,
        session: URLSession? = nil
    ) {
        self.storage = storage
        self.coreManager = coreManager
        if let session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.default
            cfg.timeoutIntervalForRequest = 15
            cfg.timeoutIntervalForResource = 25
            self.session = URLSession(configuration: cfg)
        }
    }

    public func importFromURL(
        url rawURL: String,
        customName: String? = nil,
        existingId: String? = nil,
        isEn: Bool
    ) async throws -> (profile: Profile, preview: ParsedProxiesPreview) {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let uri = URL(string: trimmed),
              let scheme = uri.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = uri.host, !host.isEmpty else {
            throw SubscriptionImportError(
                isEn ? "Please enter a valid HTTP/HTTPS URL" : "请输入有效的 HTTP/HTTPS 订阅链接"
            )
        }

        var req = URLRequest(url: uri)
        req.setValue("clash.meta/mihomo-1.19.34 Pomelo/1.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw SubscriptionImportError(
                isEn
                    ? "Subscription download failed: \(error.localizedDescription)"
                    : "订阅拉取失败：\(error.localizedDescription)"
            )
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SubscriptionImportError(
                isEn
                    ? "Subscription server returned HTTP \(http.statusCode)"
                    : "订阅服务器返回错误状态码：HTTP \(http.statusCode)"
            )
        }

        guard let rawContent = String(data: data, encoding: .utf8) else {
            throw SubscriptionImportError(isEn ? "Subscription response is not UTF-8 text" : "订阅内容非 UTF-8 文本")
        }

        let preview = try await coreManager.inspectConfig(content: rawContent, isEn: isEn)
        guard preview.valid else {
            throw SubscriptionImportError(
                preview.error ?? (isEn ? "Invalid subscription format" : "订阅配置格式无效")
            )
        }

        let storedYAML = (preview.convertedYaml?.isEmpty == false) ? preview.convertedYaml! : rawContent
        let http = response as? HTTPURLResponse

        let userInfoHeader = http?.value(forHTTPHeaderField: "subscription-userinfo")
        let dispositionHeader = http?.value(forHTTPHeaderField: "content-disposition")
        let intervalHeader = http?.value(forHTTPHeaderField: "profile-update-interval")

        let userInfo = SubscriptionUserInfo.parseHeader(userInfoHeader)
        let headerName = Self.parseFileName(dispositionHeader)
        let resolvedName: String
        if let customName, !customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolvedName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let headerName, !headerName.isEmpty {
            resolvedName = headerName
        } else {
            resolvedName = host
        }

        let id = existingId ?? "prof-\(Int64(Date().timeIntervalSince1970 * 1000))"
        let fileURL = try storage.writeProfileFile(id: id, content: storedYAML)
        let intervalHours = intervalHeader.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }

        let profile = Profile(
            id: id,
            name: resolvedName,
            filePath: fileURL.path,
            url: trimmed,
            updatedAt: Date(),
            userInfo: userInfo,
            autoUpdateIntervalHours: intervalHours,
            nodeCount: preview.nodeCount
        )
        return (profile, preview)
    }

    public func importFromLocalContent(
        name: String,
        rawContent: String,
        existingId: String? = nil,
        isEn: Bool
    ) async throws -> (profile: Profile, preview: ParsedProxiesPreview) {
        let preview = try await coreManager.inspectConfig(content: rawContent, isEn: isEn)
        guard preview.valid else {
            throw SubscriptionImportError(
                preview.error ?? (isEn ? "Invalid configuration format" : "配置文件格式无效")
            )
        }

        let storedYAML = (preview.convertedYaml?.isEmpty == false) ? preview.convertedYaml! : rawContent
        let id = existingId ?? "prof-local-\(Int64(Date().timeIntervalSince1970 * 1000))"
        let fileURL = try storage.writeProfileFile(id: id, content: storedYAML)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmedName.isEmpty ? (isEn ? "Local Profile" : "本地配置") : trimmedName

        let profile = Profile(
            id: id,
            name: resolvedName,
            filePath: fileURL.path,
            updatedAt: Date(),
            nodeCount: preview.nodeCount
        )
        return (profile, preview)
    }

    public static func parseDeepLink(_ url: URL) -> ParsedDeepLink? {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "clash" || scheme == "mihomo" else {
            return nil
        }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let queryItems = components.queryItems ?? []
        let subURL = queryItems.first(where: { $0.name.lowercased() == "url" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = queryItems.first(where: { $0.name.lowercased() == "name" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines)

        if let subURL, !subURL.isEmpty {
            return ParsedDeepLink(subscriptionURL: subURL, customName: name?.isEmpty == false ? name : nil)
        }
        return nil
    }

    public static func parseFileName(_ contentDisposition: String?) -> String? {
        guard let header = contentDisposition, !header.isEmpty else { return nil }
        if let range = header.range(of: #"filename\*=UTF-8''([^;\s]+)"#, options: [.regularExpression, .caseInsensitive]) {
            let match = String(header[range])
            if let prefixRange = match.range(of: "''") {
                let encoded = String(match[prefixRange.upperBound...])
                if let decoded = encoded.removingPercentEncoding {
                    return decoded
                        .replacingOccurrences(of: ".yaml", with: "")
                        .replacingOccurrences(of: ".yml", with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }
        if let regex = try? NSRegularExpression(pattern: #"filename="?([^";]+)"?"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: header, range: NSRange(header.startIndex..., in: header)),
           let r = Range(match.range(at: 1), in: header) {
            return String(header[r])
                .replacingOccurrences(of: ".yaml", with: "")
                .replacingOccurrences(of: ".yml", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }
}
