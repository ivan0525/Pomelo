import Foundation
import Testing
@testable import PomeloCoreKit

@Suite("ProfileModels")
struct ProfileModelsTests {
    @Test("Parses Clash subscription-userinfo header")
    func parseSubscriptionHeader() {
        let info = SubscriptionUserInfo.parseHeader(
            "upload=1048576; download=2097152; total=10737418240; expire=1893456000"
        )
        #expect(info != nil)
        #expect(info?.uploadBytes == 1_048_576)
        #expect(info?.downloadBytes == 2_097_152)
        #expect(info?.usedBytes == 3_145_728)
        #expect(info?.totalBytes == 10_737_418_240)
        #expect(info?.expireAt == Date(timeIntervalSince1970: 1_893_456_000))
    }

    @Test("Returns nil for blank or unrecognized headers")
    func parseInvalidHeader() {
        #expect(SubscriptionUserInfo.parseHeader(nil) == nil)
        #expect(SubscriptionUserInfo.parseHeader("   ") == nil)
        #expect(SubscriptionUserInfo.parseHeader("foo=bar") == nil)
    }

    @Test("Storage round-trips settings and profiles")
    func storageRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-storage-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let storage = PomeloStorage(baseDirectory: tmpDir)
        var settings = AppSettings()
        settings.theme = .dark
        settings.mixedPort = 8890
        settings.mode = .global
        try storage.saveSettings(settings)

        let loadedSettings = storage.loadSettings()
        #expect(loadedSettings == settings)

        let legacyJSON = Data("{\"theme\":\"dark\",\"liquidGlassVariant\":\"clear\",\"mixedPort\":8890}".utf8)
        let decodedLegacy = try JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        #expect(decodedLegacy.theme == .dark)
        #expect(decodedLegacy.mixedPort == 8890)

        let profile = Profile(
            id: "prof-1",
            name: "Main",
            filePath: storage.profileFileURL(id: "prof-1").path,
            url: "https://example.com/sub.yaml",
            updatedAt: Date(timeIntervalSince1970: 1_750_000_000),
            userInfo: SubscriptionUserInfo(uploadBytes: 100, downloadBytes: 200, totalBytes: 1000),
            nodeCount: 12
        )
        try storage.saveProfiles([profile])
        try storage.saveActiveProfileId(profile.id)

        let loadedProfiles = storage.loadProfiles()
        #expect(loadedProfiles.count == 1)
        #expect(loadedProfiles.first?.id == "prof-1")
        #expect(loadedProfiles.first?.userInfo?.usedBytes == 300)
        #expect(storage.loadActiveProfileId() == "prof-1")
    }
}
