import CryptoKit
import Foundation

public struct MacReleaseAsset: Equatable, Sendable {
    public let name: String
    public let downloadURL: String
    public let sizeBytes: Int64

    public init(name: String, downloadURL: String, sizeBytes: Int64 = 0) {
        self.name = name
        self.downloadURL = downloadURL
        self.sizeBytes = sizeBytes
    }

    public var isDiskImage: Bool {
        name.lowercased().hasSuffix(".dmg")
    }
}

public struct AppReleaseInfo: Equatable, Sendable {
    public let version: String
    public let tagName: String
    public let htmlURL: String
    public let releaseNotes: String?
    public let macAsset: MacReleaseAsset?
    public let sha256SumsURL: String?

    public init(
        version: String,
        tagName: String,
        htmlURL: String,
        releaseNotes: String? = nil,
        macAsset: MacReleaseAsset? = nil,
        sha256SumsURL: String? = nil
    ) {
        self.version = version
        self.tagName = tagName
        self.htmlURL = htmlURL
        self.releaseNotes = releaseNotes
        self.macAsset = macAsset
        self.sha256SumsURL = sha256SumsURL
    }
}

public enum UpdateVerificationError: LocalizedError, Sendable {
    case invalidURL(String)
    case missingAsset
    case downloadFailed(String)
    case checksumUnavailable(String)
    case checksumMismatch(expected: String, actual: String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let msg),
             .downloadFailed(let msg),
             .checksumUnavailable(let msg):
            return msg
        case .missingAsset:
            return "No compatible macOS installer asset found in release."
        case .checksumMismatch(let expected, let actual):
            return "SHA-256 verification failed.\nExpected: \(expected)\nActual:   \(actual)"
        }
    }
}

public final class MacUpdateService: @unchecked Sendable {
    public let repoSlug: String
    private let session: URLSession

    public init(repoSlug: String = "ivan0525/Pomelo", session: URLSession? = nil) {
        self.repoSlug = repoSlug
        if let session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.default
            cfg.timeoutIntervalForRequest = 15
            cfg.timeoutIntervalForResource = 120
            self.session = URLSession(configuration: cfg)
        }
    }

    public static func currentBundleVersion() -> String {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v
        }
        return "1.0.8"
    }

    public static func hostMacArchToken() -> String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x64"
        #else
        return "universal"
        #endif
    }

    public func checkLatestRelease(
        currentVersion: String? = nil,
        preferredArch: String = MacUpdateService.hostMacArchToken()
    ) async -> AppReleaseInfo? {
        guard !repoSlug.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let url = URL(string: "https://api.github.com/repos/\(repoSlug)/releases/latest") else {
            return nil
        }

        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Pomelo-macOS/1.0", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let tagName = (json["tag_name"] as? String) ?? ""
        let remoteVersion = tagName.lowercased().hasPrefix("v") ? String(tagName.dropFirst()) : tagName
        let current = currentVersion ?? Self.currentBundleVersion()

        guard !remoteVersion.isEmpty, Self.isNewerVersion(remoteVersion, current: current) else {
            return nil
        }

        let htmlURL = (json["html_url"] as? String) ?? "https://github.com/\(repoSlug)/releases/latest"
        let notes = (json["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAssets = (json["assets"] as? [[String: Any]]) ?? []

        let macAsset = Self.pickMacAsset(assets: rawAssets, preferredArch: preferredArch)
        let checksumURL = Self.pickChecksumURL(assets: rawAssets)

        return AppReleaseInfo(
            version: remoteVersion,
            tagName: tagName,
            htmlURL: htmlURL,
            releaseNotes: notes?.isEmpty == false ? notes : nil,
            macAsset: macAsset,
            sha256SumsURL: checksumURL
        )
    }

    public static func pickMacAsset(
        assets: [[String: Any]],
        preferredArch: String = hostMacArchToken()
    ) -> MacReleaseAsset? {
        var parsed: [MacReleaseAsset] = []
        for raw in assets {
            guard let name = raw["name"] as? String,
                  let dl = raw["browser_download_url"] as? String,
                  !name.isEmpty, !dl.isEmpty else {
                continue
            }
            let lower = name.lowercased()
            let looksMac = lower.contains("macos") || lower.contains("darwin") || lower.hasSuffix(".dmg")
            guard looksMac else { continue }
            guard lower.hasSuffix(".dmg") || lower.hasSuffix(".zip") else { continue }
            let size = (raw["size"] as? NSNumber)?.int64Value ?? 0
            parsed.append(MacReleaseAsset(name: name, downloadURL: dl, sizeBytes: size))
        }
        guard !parsed.isEmpty else { return nil }

        let archAliases: [String] = {
            switch preferredArch.lowercased() {
            case "arm64", "aarch64":
                return ["arm64", "aarch64", "universal"]
            case "x64", "x86_64", "amd64":
                return ["x64", "x86_64", "amd64", "universal"]
            default:
                return ["universal", "arm64", "x64"]
            }
        }()

        for alias in archAliases {
            if let match = parsed.first(where: { $0.isDiskImage && $0.name.lowercased().contains(alias) }) {
                return match
            }
        }
        if let universalOrAnyDmg = parsed.first(where: { $0.isDiskImage }) {
            return universalOrAnyDmg
        }
        for alias in archAliases {
            if let match = parsed.first(where: { $0.name.lowercased().contains(alias) }) {
                return match
            }
        }
        return parsed.first
    }

    public static func pickChecksumURL(assets: [[String: Any]]) -> String? {
        for raw in assets {
            let name = (raw["name"] as? String)?.lowercased() ?? ""
            if name == "sha256sums-macos.txt", let dl = raw["browser_download_url"] as? String {
                return dl
            }
        }
        for raw in assets {
            let name = (raw["name"] as? String)?.lowercased() ?? ""
            if name == "sha256sums.txt", let dl = raw["browser_download_url"] as? String {
                return dl
            }
        }
        return nil
    }

    public static func parseSha256(for assetName: String, content: String) -> String? {
        let target = assetName.lowercased()
        let regex = try? NSRegularExpression(pattern: #"^([a-fA-F0-9]{64})\s+\*?(.+)$"#)
        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, let regex else { continue }
            let range = NSRange(line.startIndex..., in: line)
            guard let m = regex.firstMatch(in: line, range: range),
                  let hashRange = Range(m.range(at: 1), in: line),
                  let fileRange = Range(m.range(at: 2), in: line) else {
                continue
            }
            let hash = String(line[hashRange]).lowercased()
            let listedPath = String(line[fileRange]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let basename = URL(fileURLWithPath: listedPath).lastPathComponent.lowercased()
            if listedPath == target || basename == target {
                return hash
            }
        }
        return nil
    }

    public static func isNewerVersion(_ candidate: String, current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        let b = current.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        let maxCount = max(a.count, b.count)
        for i in 0..<maxCount {
            let lhs = i < a.count ? a[i] : 0
            let rhs = i < b.count ? b[i] : 0
            if lhs > rhs { return true }
            if lhs < rhs { return false }
        }
        return false
    }

    public func downloadAndVerifyInstaller(
        release: AppReleaseInfo,
        destinationDirectory: URL,
        onProgress: (@Sendable (Int64, Int64?) -> Void)? = nil
    ) async throws -> URL {
        guard let asset = release.macAsset else {
            throw UpdateVerificationError.missingAsset
        }
        guard let assetURL = URL(string: asset.downloadURL), assetURL.scheme?.lowercased() == "https" else {
            throw UpdateVerificationError.invalidURL("Installer download URL must use HTTPS.")
        }
        guard let checksumURLStr = release.sha256SumsURL,
              let checksumURL = URL(string: checksumURLStr),
              checksumURL.scheme?.lowercased() == "https" else {
            throw UpdateVerificationError.checksumUnavailable(
                "Missing SHA-256 checksum manifest for \(asset.name)."
            )
        }

        // 1. Fetch checksum manifest first
        let (sumData, sumResp) = try await session.data(from: checksumURL)
        guard let sumHttp = sumResp as? HTTPURLResponse, (200...299).contains(sumHttp.statusCode),
              let sumText = String(data: sumData, encoding: .utf8),
              let expectedHash = Self.parseSha256(for: asset.name, content: sumText) else {
            throw UpdateVerificationError.checksumUnavailable(
                "No SHA-256 entry found for \(asset.name)."
            )
        }

        // 2. Download installer file
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let targetURL = destinationDirectory.appendingPathComponent(asset.name, isDirectory: false)
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try? FileManager.default.removeItem(at: targetURL)
        }

        let (tempFileURL, dlResp) = try await downloadWithProgress(
            url: assetURL,
            expectedTotal: asset.sizeBytes > 0 ? asset.sizeBytes : nil,
            onProgress: onProgress
        )
        guard let dlHttp = dlResp as? HTTPURLResponse, (200...299).contains(dlHttp.statusCode) else {
            try? FileManager.default.removeItem(at: tempFileURL)
            throw UpdateVerificationError.downloadFailed("Failed to download \(asset.name).")
        }

        // 3. Stream SHA-256 verification
        let actualHash = try Self.computeFileSHA256(url: tempFileURL)
        guard actualHash == expectedHash else {
            try? FileManager.default.removeItem(at: tempFileURL)
            throw UpdateVerificationError.checksumMismatch(expected: expectedHash, actual: actualHash)
        }

        try FileManager.default.moveItem(at: tempFileURL, to: targetURL)
        return targetURL
    }

    public static func computeFileSHA256(url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 65536)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func downloadWithProgress(
        url: URL,
        expectedTotal: Int64?,
        onProgress: (@Sendable (Int64, Int64?) -> Void)?
    ) async throws -> (URL, URLResponse) {
        let (asyncBytes, response) = try await session.bytes(from: url)
        let total = response.expectedContentLength > 0 ? response.expectedContentLength : expectedTotal
        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-dl-\(UUID().uuidString).part")
        FileManager.default.createFile(atPath: tmpURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: tmpURL)
        defer { try? handle.close() }

        var received: Int64 = 0
        var buffer = Data()
        buffer.reserveCapacity(65536)

        for try await byte in asyncBytes {
            buffer.append(byte)
            if buffer.count >= 32768 {
                try handle.write(contentsOf: buffer)
                received += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                onProgress?(received, total)
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            received += Int64(buffer.count)
            onProgress?(received, total)
        }
        return (tmpURL, response)
    }
}
