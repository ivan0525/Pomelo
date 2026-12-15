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

    @Test("Checks latest release strictly for matching macOS architecture and skips other platforms")
    func checkLatestReleaseIsolatesMacOS() async throws {
        // pickMacAsset must not fall back across incompatible CPU architectures
        #expect(
            MacUpdateService.pickMacAsset(
                assets: [["name": "Pomelo-v1.2.0-macos-arm64.dmg", "browser_download_url": "https://example.com/arm.dmg"]],
                preferredArch: "x64"
            ) == nil
        )
        #expect(
            MacUpdateService.pickMacAsset(
                assets: [["name": "Pomelo-v1.2.0-macos-x64.dmg", "browser_download_url": "https://example.com/x64.dmg"]],
                preferredArch: "arm64"
            ) == nil
        )
        #expect(
            MacUpdateService.pickMacAsset(
                assets: [["name": "Pomelo-v1.2.0.dmg", "browser_download_url": "https://example.com/generic.dmg"]],
                preferredArch: "x64"
            )?.name == "Pomelo-v1.2.0.dmg"
        )

        let releases: [[String: Any]] = [
            [
                "tag_name": "v1.2.0",
                "draft": true,
                "prerelease": false,
                "assets": [
                    ["name": "Pomelo-v1.2.0-macos-arm64.dmg", "browser_download_url": "https://example.com/120-arm.dmg"],
                ],
            ],
            [
                "tag_name": "v1.1.9-rc1",
                "draft": false,
                "prerelease": true,
                "assets": [
                    ["name": "Pomelo-v1.1.9-macos-arm64.dmg", "browser_download_url": "https://example.com/119-arm.dmg"],
                ],
            ],
            [
                "tag_name": "v1.1.8",
                "draft": false,
                "prerelease": false,
                "html_url": "https://github.com/ivan0525/Pomelo/releases/tag/v1.1.8",
                "assets": [
                    ["name": "Pomelo-v1.1.8-windows-x64-setup.exe", "browser_download_url": "https://example.com/118.exe"],
                    ["name": "Pomelo-v1.1.8-arm64-v8a.apk", "browser_download_url": "https://example.com/118.apk"],
                ],
            ],
            [
                "tag_name": "v1.1.5",
                "draft": false,
                "prerelease": false,
                "html_url": "https://github.com/ivan0525/Pomelo/releases/tag/v1.1.5",
                "assets": [
                    ["name": "Pomelo-v1.1.5-macos-universal.dmg", "browser_download_url": "https://example.com/115-uni.dmg"],
                ],
            ],
            [
                "tag_name": "v1.1.7",
                "draft": false,
                "prerelease": false,
                "html_url": "https://github.com/ivan0525/Pomelo/releases/tag/v1.1.7",
                "body": "macOS arm64 hotfix",
                "assets": [
                    ["name": "Pomelo-v1.1.7-macos-arm64.dmg", "browser_download_url": "https://example.com/117-arm.dmg"],
                    ["name": "SHA256SUMS-macos.txt", "browser_download_url": "https://example.com/117-sums.txt"],
                ],
            ],
        ]
        let payload = try JSONSerialization.data(withJSONObject: releases)

        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [OtaMockURLProtocol.self]
        let service = MacUpdateService(repoSlug: "ivan0525/Pomelo", session: URLSession(configuration: cfg))

        OtaMockURLProtocol.handler = { req in
            let url = req.url!
            #expect(url.path.hasSuffix("/releases"))
            let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (http, payload)
        }

        // Apple Silicon picks v1.1.7 (highest SemVer even when listed after v1.1.5), skipping v1.1.8 Win/Android and draft/prerelease
        let armUpdate = await service.checkLatestRelease(currentVersion: "1.1.5", preferredArch: "arm64")
        #expect(armUpdate?.version == "1.1.7")
        #expect(armUpdate?.macAsset?.name == "Pomelo-v1.1.7-macos-arm64.dmg")
        #expect(armUpdate?.htmlURL == "https://github.com/ivan0525/Pomelo/releases/tag/v1.1.7")

        // Apple Silicon already on v1.1.7 gets nil despite v1.1.8 Win/Android release
        #expect(await service.checkLatestRelease(currentVersion: "1.1.7", preferredArch: "arm64") == nil)

        // Intel skips v1.1.7 (arm64-only) and v1.1.8 (Win/Android); picks v1.1.5 universal when on v1.1.4
        let x64Update = await service.checkLatestRelease(currentVersion: "1.1.4", preferredArch: "x64")
        #expect(x64Update?.version == "1.1.5")
        #expect(x64Update?.macAsset?.name == "Pomelo-v1.1.5-macos-universal.dmg")
        #expect(await service.checkLatestRelease(currentVersion: "1.1.5", preferredArch: "x64") == nil)
    }
}
