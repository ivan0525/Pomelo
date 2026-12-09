import Foundation

public enum AdBlockRuleError: LocalizedError, Sendable {
    case invalidURL(String)
    case httpStatus(url: String, statusCode: Int)
    case invalidRuleSetData(url: String, byteCount: Int)
    case allMirrorsFailed(preset: AdBlockPreset, lastError: String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let url):
            return "Invalid AdBlock rule-set URL: \(url)"
        case .httpStatus(let url, let statusCode):
            return "HTTP \(statusCode) downloading \(url)"
        case .invalidRuleSetData(let url, let byteCount):
            return "Invalid MRS rule-set binary from \(url) (\(byteCount) bytes)"
        case .allMirrorsFailed(let preset, let lastError):
            return "Failed to download AdBlock ruleset (\(preset.rawValue)): \(lastError)"
        }
    }
}

public actor AdBlockRuleService {
    public typealias Fetcher = @Sendable (URL) async throws -> Data

    private static let zstdMagic: [UInt8] = [0x28, 0xB5, 0x2F, 0xFD]
    private static let minValidBytes = 16

    private let fetcher: Fetcher

    public init(fetcher: Fetcher? = nil) {
        if let fetcher {
            self.fetcher = fetcher
        } else {
            self.fetcher = Self.defaultFetcher
        }
    }

    public static func isValidMrsBinary(_ data: Data) -> Bool {
        guard data.count >= minValidBytes else { return false }
        return data.prefix(4).elementsEqual(zstdMagic)
    }

    public static func cachedFileURL(homeDir: URL, preset: AdBlockPreset) -> URL {
        homeDir.appendingPathComponent("rulesets/pomelo-adblock-\(preset.rawValue).mrs", isDirectory: false)
    }

    public static func hasValidCache(homeDir: URL, preset: AdBlockPreset) -> Bool {
        let url = cachedFileURL(homeDir: homeDir, preset: preset)
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return false }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: minValidBytes) else { return false }
        return isValidMrsBinary(head)
    }

    @discardableResult
    public static func copyCachedRuleSet(
        from sourceHomeDir: URL,
        to destinationHomeDir: URL,
        preset: AdBlockPreset
    ) throws -> Bool {
        guard sourceHomeDir.standardizedFileURL != destinationHomeDir.standardizedFileURL else {
            return hasValidCache(homeDir: destinationHomeDir, preset: preset)
        }
        guard hasValidCache(homeDir: sourceHomeDir, preset: preset) else {
            return false
        }
        let sourceURL = cachedFileURL(homeDir: sourceHomeDir, preset: preset)
        let data = try Data(contentsOf: sourceURL)
        guard isValidMrsBinary(data) else { return false }
        let destURL = cachedFileURL(homeDir: destinationHomeDir, preset: preset)
        try writeAtomically(data: data, to: destURL)
        return true
    }

    public func ensureRuleSet(
        homeDir: URL,
        preset: AdBlockPreset,
        forceRefresh: Bool = false
    ) async throws -> URL {
        let targetURL = Self.cachedFileURL(homeDir: homeDir, preset: preset)
        if !forceRefresh && Self.hasValidCache(homeDir: homeDir, preset: preset) {
            return targetURL
        }

        var lastErrorDescription = "No mirrors configured"
        for urlString in preset.urls {
            guard let url = URL(string: urlString) else {
                lastErrorDescription = AdBlockRuleError.invalidURL(urlString).localizedDescription
                continue
            }
            do {
                let data = try await fetcher(url)
                guard Self.isValidMrsBinary(data) else {
                    lastErrorDescription = AdBlockRuleError.invalidRuleSetData(
                        url: urlString,
                        byteCount: data.count
                    ).localizedDescription
                    continue
                }
                try Self.writeAtomically(data: data, to: targetURL)
                return targetURL
            } catch {
                lastErrorDescription = error.localizedDescription
            }
        }

        throw AdBlockRuleError.allMirrorsFailed(preset: preset, lastError: lastErrorDescription)
    }

    private static func writeAtomically(data: Data, to targetURL: URL) throws {
        let fm = FileManager.default
        let dir = targetURL.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let tmpURL = dir.appendingPathComponent(".pomelo-adblock-\(UUID().uuidString).tmp", isDirectory: false)
        var moved = false
        defer {
            if !moved {
                try? fm.removeItem(at: tmpURL)
            }
        }

        try data.write(to: tmpURL, options: .atomic)
        if fm.fileExists(atPath: targetURL.path) {
            _ = try fm.replaceItemAt(targetURL, withItemAt: tmpURL)
        } else {
            try fm.moveItem(at: tmpURL, to: targetURL)
        }
        moved = true
    }

    private static let defaultFetcher: Fetcher = { url in
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Pomelo/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AdBlockRuleError.httpStatus(url: url.absoluteString, statusCode: http.statusCode)
        }
        return data
    }
}
