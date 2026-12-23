import CryptoKit
import Foundation
import os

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
            cfg.timeoutIntervalForResource = 600
            self.session = URLSession(configuration: cfg)
        }
    }

    public static func currentBundleVersion() -> String {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v
        }
        return "1.1.11"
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
              let url = URL(string: "https://api.github.com/repos/\(repoSlug)/releases?per_page=30") else {
            return nil
        }

        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Pomelo-macOS/1.0", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let releases = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return nil
        }

        let current = currentVersion ?? Self.currentBundleVersion()
        var best: AppReleaseInfo?

        for json in releases {
            if (json["draft"] as? Bool) == true || (json["prerelease"] as? Bool) == true {
                continue
            }
            let tagName = ((json["tag_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let remoteVersion = tagName.lowercased().hasPrefix("v") ? String(tagName.dropFirst()) : tagName
            guard !remoteVersion.isEmpty, Self.isNewerVersion(remoteVersion, current: current) else {
                continue
            }
            if let existing = best, !Self.isNewerVersion(remoteVersion, current: existing.version) {
                continue
            }

            let rawAssets = (json["assets"] as? [[String: Any]]) ?? []
            guard let macAsset = Self.pickMacAsset(assets: rawAssets, preferredArch: preferredArch) else {
                continue
            }

            let rawHTML = ((json["html_url"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let htmlURL = rawHTML.isEmpty ? "https://github.com/\(repoSlug)/releases/tag/\(tagName)" : rawHTML
            let notes = (json["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let checksumURL = Self.pickChecksumURL(assets: rawAssets)

            best = AppReleaseInfo(
                version: remoteVersion,
                tagName: tagName,
                htmlURL: htmlURL,
                releaseNotes: notes?.isEmpty == false ? notes : nil,
                macAsset: macAsset,
                sha256SumsURL: checksumURL
            )
        }

        return best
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

        let armTokens = ["arm64", "aarch64"]
        let x64Tokens = ["x64", "x86_64", "amd64"]
        let (archAliases, excludedTokens): ([String], [String]) = {
            switch preferredArch.lowercased() {
            case "arm64", "aarch64":
                return (["arm64", "aarch64", "universal"], x64Tokens)
            case "x64", "x86_64", "amd64":
                return (["x64", "x86_64", "amd64", "universal"], armTokens)
            default:
                return (["universal", "arm64", "x64"], [])
            }
        }()

        let isCompatible: (MacReleaseAsset) -> Bool = { asset in
            let lower = asset.name.lowercased()
            if lower.contains("universal") { return true }
            return !excludedTokens.contains(where: { lower.contains($0) })
        }

        let compatible = parsed.filter(isCompatible)
        guard !compatible.isEmpty else { return nil }

        for alias in archAliases {
            if let match = compatible.first(where: { $0.isDiskImage && $0.name.lowercased().contains(alias) }) {
                return match
            }
        }
        if let untaggedDmg = compatible.first(where: { $0.isDiskImage }) {
            return untaggedDmg
        }
        for alias in archAliases {
            if let match = compatible.first(where: { $0.name.lowercased().contains(alias) }) {
                return match
            }
        }
        return compatible.first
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
        onProgress: (@Sendable (Int64, Int64?) -> Void)? = nil,
        onVerifying: (@Sendable () -> Void)? = nil
    ) async throws -> URL {
        guard let asset = release.macAsset else {
            throw UpdateVerificationError.missingAsset
        }
        guard !asset.name.isEmpty,
              URL(fileURLWithPath: asset.name).lastPathComponent == asset.name,
              asset.name != ".",
              asset.name != ".." else {
            throw UpdateVerificationError.invalidURL("Invalid installer asset filename.")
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

        try Task.checkCancellation()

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
        defer { try? FileManager.default.removeItem(at: tempFileURL) }

        guard let dlHttp = dlResp as? HTTPURLResponse, (200...299).contains(dlHttp.statusCode) else {
            throw UpdateVerificationError.downloadFailed("Failed to download \(asset.name).")
        }

        try Task.checkCancellation()

        // 3. Stream SHA-256 verification
        onVerifying?()
        let actualHash = try await Task.detached(priority: .userInitiated) {
            try Self.computeFileSHA256(url: tempFileURL)
        }.value
        guard actualHash == expectedHash else {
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
        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-dl-\(UUID().uuidString).part")
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let delegate = DownloadTaskCoordinator(
                    destinationURL: tmpURL,
                    expectedTotal: expectedTotal,
                    onProgress: onProgress,
                    continuation: continuation
                )
                task.delegate = delegate
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }
}

private final class DownloadTaskCoordinator: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private struct State: Sendable {
        var lastBytes: Int64 = 0
        var lastInstant: ContinuousClock.Instant = .now
        var moveError: (any Error)?
        var movedFile = false
        var continuation: CheckedContinuation<(URL, URLResponse), Error>?
    }

    private let destinationURL: URL
    private let expectedTotal: Int64?
    private let onProgress: (@Sendable (Int64, Int64?) -> Void)?
    private let state: OSAllocatedUnfairLock<State>

    init(
        destinationURL: URL,
        expectedTotal: Int64?,
        onProgress: (@Sendable (Int64, Int64?) -> Void)?,
        continuation: CheckedContinuation<(URL, URLResponse), Error>
    ) {
        self.destinationURL = destinationURL
        self.expectedTotal = expectedTotal
        self.onProgress = onProgress
        self.state = OSAllocatedUnfairLock(initialState: State(continuation: continuation))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let onProgress else { return }
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : expectedTotal
        let finished = total.map { totalBytesWritten >= $0 } ?? false
        let now = ContinuousClock.now
        let shouldEmit = state.withLock { current -> Bool in
            if finished || current.lastBytes == 0
                || totalBytesWritten - current.lastBytes >= 65536
                || now - current.lastInstant >= .milliseconds(50) {
                current.lastBytes = totalBytesWritten
                current.lastInstant = now
                return true
            }
            return false
        }
        if shouldEmit {
            onProgress(totalBytesWritten, total)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try? FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: location, to: destinationURL)
            state.withLock { $0.movedFile = true }
        } catch {
            state.withLock { $0.moveError = error }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let outcome = state.withLock { current -> (CheckedContinuation<(URL, URLResponse), Error>?, (any Error)?, Bool) in
            let cont = current.continuation
            current.continuation = nil
            return (cont, current.moveError, current.movedFile)
        }
        guard let continuation = outcome.0 else { return }

        if let error {
            try? FileManager.default.removeItem(at: destinationURL)
            continuation.resume(throwing: error)
            return
        }
        if let moveError = outcome.1 {
            try? FileManager.default.removeItem(at: destinationURL)
            continuation.resume(throwing: moveError)
            return
        }
        guard outcome.2, let response = task.response else {
            try? FileManager.default.removeItem(at: destinationURL)
            continuation.resume(throwing: URLError(.badServerResponse))
            return
        }
        continuation.resume(returning: (destinationURL, response))
    }
}
