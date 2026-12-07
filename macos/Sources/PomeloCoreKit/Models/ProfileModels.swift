import Foundation

public struct SubscriptionUserInfo: Codable, Equatable, Sendable {
    public let uploadBytes: Int64
    public let downloadBytes: Int64
    public let totalBytes: Int64
    public let expireAt: Date?

    public init(
        uploadBytes: Int64 = 0,
        downloadBytes: Int64 = 0,
        totalBytes: Int64 = 0,
        expireAt: Date? = nil
    ) {
        self.uploadBytes = uploadBytes
        self.downloadBytes = downloadBytes
        self.totalBytes = totalBytes
        self.expireAt = expireAt
    }

    public var usedBytes: Int64 {
        uploadBytes + downloadBytes
    }

    public var usedRatio: Double {
        guard totalBytes > 0 else { return 0 }
        return min(max(Double(usedBytes) / Double(totalBytes), 0.0), 1.0)
    }

    public var isExpired: Bool {
        guard let expireAt else { return false }
        return Date() > expireAt
    }

    /// Parses standard Clash `subscription-userinfo` HTTP header:
    /// `upload=1024; download=2048; total=107374182400; expire=1798761600`
    public static func parseHeader(_ headerValue: String?) -> SubscriptionUserInfo? {
        guard let headerValue, !headerValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        var upload: Int64 = 0
        var download: Int64 = 0
        var total: Int64 = 0
        var expireAt: Date?
        var matchedAny = false

        for part in headerValue.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard kv.count == 2, let value = Int64(kv[1]) else { continue }
            switch kv[0].lowercased() {
            case "upload":
                upload = value
                matchedAny = true
            case "download":
                download = value
                matchedAny = true
            case "total":
                total = value
                matchedAny = true
            case "expire":
                if value > 0 {
                    expireAt = Date(timeIntervalSince1970: TimeInterval(value))
                }
                matchedAny = true
            default:
                break
            }
        }

        guard matchedAny else { return nil }
        return SubscriptionUserInfo(
            uploadBytes: upload,
            downloadBytes: download,
            totalBytes: total,
            expireAt: expireAt
        )
    }
}

public struct Profile: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var name: String
    public var url: String?
    public var filePath: String
    public var updatedAt: Date?
    public var userInfo: SubscriptionUserInfo?
    public var autoUpdateIntervalHours: Int?
    public var nodeCount: Int

    public init(
        id: String,
        name: String,
        filePath: String,
        url: String? = nil,
        updatedAt: Date? = nil,
        userInfo: SubscriptionUserInfo? = nil,
        autoUpdateIntervalHours: Int? = nil,
        nodeCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.filePath = filePath
        self.updatedAt = updatedAt
        self.userInfo = userInfo
        self.autoUpdateIntervalHours = autoUpdateIntervalHours
        self.nodeCount = nodeCount
    }

    public var isRemote: Bool {
        guard let url else { return false }
        return !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
