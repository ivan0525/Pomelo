import Foundation
import Testing
@testable import PomeloCoreKit

private actor CallCounter {
    private(set) var urls: [URL] = []

    func record(_ url: URL) -> Int {
        urls.append(url)
        return urls.count
    }
}

@Suite("AdBlock")
struct AdBlockTests {
    private static func makeValidMrsData(extraBytes: Int = 32, fill: UInt8 = 0xAA) -> Data {
        var bytes: [UInt8] = [0x28, 0xB5, 0x2F, 0xFD]
        bytes.append(contentsOf: Array(repeating: fill, count: max(12, extraBytes)))
        return Data(bytes)
    }

    @Test("AppSettings decodes legacy JSON without adBlock using safe defaults")
    func legacyAppSettingsBackwardsCompatibility() throws {
        let legacyJSON = Data("""
        {
            "theme": "dark",
            "mixedPort": 7890,
            "bypassLan": true
        }
        """.utf8)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        #expect(decoded.theme == .dark)
        #expect(decoded.adBlock.enabled == false)
        #expect(decoded.adBlock.preset == .balanced)
        #expect(decoded.adBlock.allowlist.isEmpty)
        #expect(decoded.adBlock.rejectAction == .reject)

        let partialAdBlockJSON = Data("""
        {
            "adBlock": {
                "enabled": true
            }
        }
        """.utf8)
        let partialDecoded = try JSONDecoder().decode(AppSettings.self, from: partialAdBlockJSON)
        #expect(partialDecoded.adBlock.enabled == true)
        #expect(partialDecoded.adBlock.preset == .balanced)
        #expect(partialDecoded.adBlock.allowlist.isEmpty)
        #expect(partialDecoded.adBlock.rejectAction == .reject)
    }

    @Test("normalizeDomain strips schemes, paths, ports, wildcard prefixes, and rejects invalid inputs")
    func normalizeDomainEdgeCases() {
        #expect(AdBlockConfig.normalizeDomain("Example.COM") == "example.com")
        #expect(AdBlockConfig.normalizeDomain("  https://Ads.Example.com:443/path?a=1#frag  ") == "ads.example.com")
        #expect(AdBlockConfig.normalizeDomain("http://tracker.site:8080/js/a.js") == "tracker.site")
        #expect(AdBlockConfig.normalizeDomain("+.doubleclick.net") == "doubleclick.net")
        #expect(AdBlockConfig.normalizeDomain("*.analytics.google.com") == "analytics.google.com")
        #expect(AdBlockConfig.normalizeDomain(".sub-1.example.co.uk") == "sub-1.example.co.uk")

        // Invalid cases
        #expect(AdBlockConfig.normalizeDomain("") == nil)
        #expect(AdBlockConfig.normalizeDomain("   ") == nil)
        #expect(AdBlockConfig.normalizeDomain("localhost") == nil)
        #expect(AdBlockConfig.normalizeDomain("bad domain.com") == nil)
        #expect(AdBlockConfig.normalizeDomain("bad\tdomain.com") == nil)
        #expect(AdBlockConfig.normalizeDomain("example.com:abc") == nil)
        #expect(AdBlockConfig.normalizeDomain("example.com:") == nil)
        #expect(AdBlockConfig.normalizeDomain("..example.com") == nil)
        #expect(AdBlockConfig.normalizeDomain("example..com") == nil)
        #expect(AdBlockConfig.normalizeDomain("example.com.") == nil)
        #expect(AdBlockConfig.normalizeDomain("exa_mple.com") == nil)
        #expect(AdBlockConfig.normalizeDomain("例子.com") == nil)
    }

    @Test("normalizeAllowlist deduplicates and preserves insertion order")
    func normalizeAllowlistOrderAndDedup() {
        let input = [
            "  https://ADS.Example.com/test ",
            "invalid",
            "+.example.org",
            "*.ads.example.com:443",
            ".sub.domain.net",
            "example.org",
            "",
        ]
        let normalized = AdBlockConfig.normalizeAllowlist(input)
        #expect(normalized == ["ads.example.com", "example.org", "sub.domain.net"])
    }

    @Test("isValidMrsBinary accepts >=16B zstd frames and rejects HTML or truncated bytes")
    func mrsBinaryValidation() {
        #expect(AdBlockRuleService.isValidMrsBinary(Self.makeValidMrsData(extraBytes: 12)) == true)
        #expect(AdBlockRuleService.isValidMrsBinary(Self.makeValidMrsData(extraBytes: 64)) == true)

        // Truncated (magic only, or 15 bytes total)
        let magicOnly = Data([0x28, 0xB5, 0x2F, 0xFD])
        let fifteenBytes = Data([0x28, 0xB5, 0x2F, 0xFD] + Array(repeating: UInt8(0x01), count: 11))
        #expect(AdBlockRuleService.isValidMrsBinary(magicOnly) == false)
        #expect(AdBlockRuleService.isValidMrsBinary(fifteenBytes) == false)

        // HTML error page / wrong magic
        let html = Data("<html><body>502 Bad Gateway</body></html>".utf8)
        #expect(AdBlockRuleService.isValidMrsBinary(html) == false)
        #expect(AdBlockRuleService.isValidMrsBinary(Data()) == false)
    }

    @Test("ensureRuleSet falls back across mirrors, writes atomically, and reuses valid cache")
    func ensureRuleSetMirrorFallbackAndCache() async throws {
        let tmpHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-adblock-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpHome) }

        let counter = CallCounter()
        let validPayload = Self.makeValidMrsData(extraBytes: 40, fill: 0x42)

        let service = AdBlockRuleService { url in
            let attempt = await counter.record(url)
            if attempt == 1 {
                throw URLError(.timedOut)
            }
            if attempt == 2 {
                return validPayload
            }
            return Self.makeValidMrsData(extraBytes: 40, fill: 0x99)
        }

        #expect(AdBlockRuleService.hasValidCache(homeDir: tmpHome, preset: .balanced) == false)

        let cachedURL = try await service.ensureRuleSet(homeDir: tmpHome, preset: .balanced)
        #expect(cachedURL == AdBlockRuleService.cachedFileURL(homeDir: tmpHome, preset: .balanced))
        #expect(AdBlockRuleService.hasValidCache(homeDir: tmpHome, preset: .balanced) == true)
        #expect(try Data(contentsOf: cachedURL) == validPayload)

        let attemptsAfterDownload = await counter.urls.count
        #expect(attemptsAfterDownload == 2)
        let attemptedURLs = await counter.urls.map(\.absoluteString)
        #expect(attemptedURLs == [AdBlockPreset.balanced.urls[0], AdBlockPreset.balanced.urls[1]])

        // Second call uses cache without calling fetcher
        let secondURL = try await service.ensureRuleSet(homeDir: tmpHome, preset: .balanced)
        #expect(secondURL == cachedURL)
        #expect(await counter.urls.count == 2)

        // Force refresh re-fetches and replaces file
        let refreshedURL = try await service.ensureRuleSet(homeDir: tmpHome, preset: .balanced, forceRefresh: true)
        #expect(refreshedURL == cachedURL)
        #expect(await counter.urls.count == 3)
        #expect(try Data(contentsOf: refreshedURL) == Self.makeValidMrsData(extraBytes: 40, fill: 0x99))

        // Copy cached ruleset to TUN home
        let tunHome = tmpHome.appendingPathComponent("tun", isDirectory: true)
        let copied = try AdBlockRuleService.copyCachedRuleSet(from: tmpHome, to: tunHome, preset: .balanced)
        #expect(copied == true)
        #expect(AdBlockRuleService.hasValidCache(homeDir: tunHome, preset: .balanced) == true)
    }

    @Test("ensureRuleSet skips invalid HTML mirror response and throws when all mirrors fail")
    func ensureRuleSetRejectsInvalidMirrors() async throws {
        let tmpHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-adblock-fail-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpHome) }

        let counter = CallCounter()
        let service = AdBlockRuleService { url in
            _ = await counter.record(url)
            return Data("<!doctype html><html>404 Not Found</html>".utf8)
        }

        await #expect(throws: AdBlockRuleError.self) {
            _ = try await service.ensureRuleSet(homeDir: tmpHome, preset: .strict)
        }
        #expect(await counter.urls.count == AdBlockPreset.strict.urls.count)
        #expect(AdBlockRuleService.hasValidCache(homeDir: tmpHome, preset: .strict) == false)
    }

    @Test("CoreRuntimeOptions encodes adBlock JSON matching Go config_tools wire contract")
    func coreRuntimeOptionsAdBlockJSON() throws {
        var settings = AppSettings()
        settings.adBlock = AdBlockConfig(
            enabled: true,
            preset: .strict,
            allowlist: ["https://Allowed.Example.com/path", "+.allowed.example.com", "ok.org"],
            rejectAction: .rejectDrop
        )

        let opts = CoreRuntimeOptions(
            controllerAddress: "127.0.0.1:19090",
            controllerSecret: "secret-123",
            settings: settings
        )

        let data = try JSONEncoder().encode(opts)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let adBlock = try #require(root["adBlock"] as? [String: Any])

        #expect(adBlock["enabled"] as? Bool == true)
        #expect(adBlock["preset"] as? String == "strict")
        #expect(adBlock["allowlist"] as? [String] == ["allowed.example.com", "ok.org"])
        #expect(adBlock["rejectAction"] as? String == "reject-drop")
        #expect(adBlock["ruleSetUrl"] as? String == AdBlockPreset.strict.primaryURL)
        #expect(adBlock["ruleSetPath"] as? String == "./rulesets/pomelo-adblock-strict.mrs")

        // When disabled, adBlock is omitted
        var disabledSettings = AppSettings()
        disabledSettings.adBlock.enabled = false
        let disabledOpts = CoreRuntimeOptions(
            controllerAddress: "127.0.0.1:19090",
            controllerSecret: "secret-123",
            settings: disabledSettings
        )
        let disabledData = try JSONEncoder().encode(disabledOpts)
        let disabledRoot = try #require(JSONSerialization.jsonObject(with: disabledData) as? [String: Any])
        #expect(disabledRoot["adBlock"] == nil)
    }
}
