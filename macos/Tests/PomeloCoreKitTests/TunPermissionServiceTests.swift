import Foundation
import Testing
@testable import PomeloCoreKit

@Suite("TunPermissionService")
struct TunPermissionServiceTests {
    @Test("Reports runningAsRoot when EUID is 0")
    func rootEuidIsReady() {
        let st = TunPermissionService.status(
            bundledCoreURL: nil,
            helperPath: "/nonexistent/helper",
            currentEuid: 0
        )
        #expect(st == .runningAsRoot)
        #expect(st.isReady)
    }

    @Test("Reports notAuthorized for missing or unprivileged helper")
    func missingOrNonSetuidHelper() throws {
        let missing = TunPermissionService.status(
            bundledCoreURL: nil,
            helperPath: "/tmp/pomelo-nonexistent-\(UUID().uuidString)",
            currentEuid: 501
        )
        #expect(missing == .notAuthorized)
        #expect(!missing.isReady)

        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-helper-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpURL) }
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: tmpURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmpURL.path)

        let unprivileged = TunPermissionService.status(
            bundledCoreURL: nil,
            helperPath: tmpURL.path,
            currentEuid: 501
        )
        #expect(unprivileged == .notAuthorized)
    }

    @Test("Escapes shell single quotes and AppleScript strings safely")
    func quotingHelpers() {
        #expect(
            TunPermissionService.shellSingleQuoted("/Applications/My 'App'/Pomelo.app")
                == "'/Applications/My '\\''App'\\''/Pomelo.app'"
        )
        #expect(
            TunPermissionService.appleScriptStringEscaped("Say \"Hi\" \\ now")
                == "Say \\\"Hi\\\" \\\\ now"
        )
    }

    @Test("Storage creates isolated tunCoreHomeDirectory alongside coreHomeDirectory")
    func isolatedTunCoreHome() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-tun-storage-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let storage = PomeloStorage(baseDirectory: tmpDir)
        try storage.ensureDirectories()

        var isDir: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: storage.tunCoreHomeDirectory.path, isDirectory: &isDir))
        #expect(isDir.boolValue)
        #expect(storage.tunCoreHomeDirectory.path != storage.coreHomeDirectory.path)
    }

    @Test("SHA-256 hash cache hits on unchanged file and invalidates on modification")
    func sha256CacheHitsAndInvalidates() throws {
        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-hash-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpURL) }

        try Data("alpha-1234".utf8).write(to: tmpURL)
        let digest1 = TunPermissionService.sha256HexForTesting(filePath: tmpURL.path)
        let digest2 = TunPermissionService.sha256HexForTesting(filePath: tmpURL.path)
        #expect(digest1 != nil)
        #expect(digest1 == digest2)

        // Different size rewrite must invalidate immediately
        try Data("alpha-1234-longer".utf8).write(to: tmpURL)
        let digest3 = TunPermissionService.sha256HexForTesting(filePath: tmpURL.path)
        #expect(digest3 != nil)
        #expect(digest3 != digest1)

        // Same-size rewrite with explicit mtime change must also invalidate
        try Data("bravo-5678-longer".utf8).write(to: tmpURL)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)],
            ofItemAtPath: tmpURL.path
        )
        let digest4 = TunPermissionService.sha256HexForTesting(filePath: tmpURL.path)
        #expect(digest4 != nil)
        #expect(digest4 != digest3)
    }

    @Test("statusAsync matches synchronous status off main actor")
    func statusAsyncWorks() async {
        let rootStatus = await TunPermissionService.statusAsync(
            bundledCoreURL: nil,
            helperPath: "/nonexistent/helper",
            currentEuid: 0
        )
        #expect(rootStatus == .runningAsRoot)

        let missingStatus = await TunPermissionService.statusAsync(
            bundledCoreURL: nil,
            helperPath: "/tmp/pomelo-missing-\(UUID().uuidString)",
            currentEuid: 501
        )
        #expect(missingStatus == .notAuthorized)
    }
}
