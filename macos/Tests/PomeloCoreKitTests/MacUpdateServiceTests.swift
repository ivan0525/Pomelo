import CryptoKit
import Foundation
import Testing
@testable import PomeloCoreKit

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }

    func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

private final class OtaMockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (resp, data) = try handler(request)
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@Suite("MacUpdateService", .serialized)
struct MacUpdateServiceTests {
    @Test("Compares SemVer numbers accurately")
    func semVerComparison() {
        #expect(MacUpdateService.isNewerVersion("1.0.9", current: "1.0.8") == true)
        #expect(MacUpdateService.isNewerVersion("1.1.0", current: "1.0.9") == true)
        #expect(MacUpdateService.isNewerVersion("1.0.8", current: "1.0.8") == false)
        #expect(MacUpdateService.isNewerVersion("1.0.7", current: "1.0.8") == false)
    }

    @Test("Selects architecture-appropriate macOS DMG asset and checksum manifest")
    func pickAssetAndChecksum() {
        let assets: [[String: Any]] = [
            ["name": "Pomelo-v1.0.9-windows-x64-setup.exe", "browser_download_url": "https://example.com/win.exe", "size": 100],
            ["name": "Pomelo-v1.0.9-macos-x64.dmg", "browser_download_url": "https://example.com/x64.dmg", "size": 200],
            ["name": "Pomelo-v1.0.9-macos-arm64.dmg", "browser_download_url": "https://example.com/arm64.dmg", "size": 300],
            ["name": "Pomelo-v1.0.9-macos-universal.dmg", "browser_download_url": "https://example.com/uni.dmg", "size": 400],
            ["name": "SHA256SUMS-macos.txt", "browser_download_url": "https://example.com/SHA256SUMS-macos.txt"],
        ]

        let armAsset = MacUpdateService.pickMacAsset(assets: assets, preferredArch: "arm64")
        #expect(armAsset?.name == "Pomelo-v1.0.9-macos-arm64.dmg")

        let x64Asset = MacUpdateService.pickMacAsset(assets: assets, preferredArch: "x64")
        #expect(x64Asset?.name == "Pomelo-v1.0.9-macos-x64.dmg")

        let sumURL = MacUpdateService.pickChecksumURL(assets: assets)
        #expect(sumURL == "https://example.com/SHA256SUMS-macos.txt")

        let manifest = """
        aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  Pomelo-v1.0.9-macos-x64.dmg
        bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb *dist/Pomelo-v1.0.9-macos-arm64.dmg
        """
        #expect(
            MacUpdateService.parseSha256(for: "Pomelo-v1.0.9-macos-arm64.dmg", content: manifest)
                == "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
        )
    }

    @Test("Verifies downloaded DMG SHA-256 and rejects tampered downloads")
    func downloadAndVerifySHA256() async throws {
        let payload = Data("fake-dmg-binary-payload-for-pomelo-test".utf8)
        let validHash = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let wrongHash = String(repeating: "0", count: 64)

        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [OtaMockURLProtocol.self]
        let service = MacUpdateService(repoSlug: "ivan0525/Pomelo", session: URLSession(configuration: cfg))

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-ota-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let release = AppReleaseInfo(
            version: "1.0.9",
            tagName: "v1.0.9",
            htmlURL: "https://github.com/ivan0525/Pomelo/releases/tag/v1.0.9",
            macAsset: MacReleaseAsset(
                name: "Pomelo-v1.0.9-macos-arm64.dmg",
                downloadURL: "https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/Pomelo-v1.0.9-macos-arm64.dmg",
                sizeBytes: Int64(payload.count)
            ),
            sha256SumsURL: "https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/SHA256SUMS-macos.txt"
        )

        OtaMockURLProtocol.handler = { req in
            let url = req.url!
            let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            if url.lastPathComponent == "SHA256SUMS-macos.txt" {
                return (http, Data("\(validHash)  Pomelo-v1.0.9-macos-arm64.dmg\n".utf8))
            }
            return (http, payload)
        }

        let progressFlag = LockedFlag()
        let verifyingFlag = LockedFlag()
        let downloaded = try await service.downloadAndVerifyInstaller(
            release: release,
            destinationDirectory: tmpDir,
            onProgress: { received, _ in
                if received > 0 { progressFlag.set() }
            },
            onVerifying: {
                verifyingFlag.set()
            }
        )
        #expect(FileManager.default.fileExists(atPath: downloaded.path))
        #expect(verifyingFlag.get() == true)
        #expect(progressFlag.get() == true)

        // Reject path-traversal asset names
        let badRelease = AppReleaseInfo(
            version: "1.0.9",
            tagName: "v1.0.9",
            htmlURL: "https://github.com/ivan0525/Pomelo/releases/tag/v1.0.9",
            macAsset: MacReleaseAsset(
                name: "../evil.dmg",
                downloadURL: "https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/evil.dmg"
            ),
            sha256SumsURL: "https://github.com/ivan0525/Pomelo/releases/download/v1.0.9/SHA256SUMS-macos.txt"
        )
        await #expect(throws: UpdateVerificationError.self) {
            _ = try await service.downloadAndVerifyInstaller(release: badRelease, destinationDirectory: tmpDir)
        }

        // Tampered checksum check
        OtaMockURLProtocol.handler = { req in
            let url = req.url!
            let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            if url.lastPathComponent == "SHA256SUMS-macos.txt" {
                return (http, Data("\(wrongHash)  Pomelo-v1.0.9-macos-arm64.dmg\n".utf8))
            }
            return (http, payload)
        }

        await #expect(throws: UpdateVerificationError.self) {
            _ = try await service.downloadAndVerifyInstaller(release: release, destinationDirectory: tmpDir)
        }
    }
}
