import Foundation
import Testing
@testable import PomeloCoreKit

@Suite("CoreProcessIntegration")
struct CoreProcessIntegrationTests {
    @Test("Executes compiled pomelo-core version, inspect-config, and build-runtime when present")
    func coreCliEndToEnd() async throws {
        let manager = CoreProcessManager()
        guard manager.resolveCoreExecutableURL() != nil else {
            // Skipped when pomelo-core hasn't been compiled yet
            return
        }

        let version = await manager.getCoreVersion()
        #expect(version != nil)
        #expect(!(version ?? "").isEmpty)

        let rawYaml = """
        mixed-port: 7890
        proxies:
          - name: "Tokyo-01"
            type: ss
            server: 1.2.3.4
            port: 8388
            cipher: aes-128-gcm
            password: secret
        proxy-groups:
          - name: "Proxy"
            type: select
            proxies:
              - Tokyo-01
        rules:
          - MATCH,Proxy
        """

        let preview = try await manager.inspectConfig(content: rawYaml, isEn: true)
        #expect(preview.valid == true)
        #expect(preview.nodeCount == 1)
        #expect(preview.groupOrder == ["Proxy"])
        #expect(preview.proxies["Tokyo-01"]?.shortProtocolTag == "SS")

        let shareLinkPreview = try await manager.inspectConfig(
            content: "ss://YWVzLTEyOC1nY206cGFzc3dvcmQ=@1.2.3.4:8388#SG-Test",
            isEn: true
        )
        #expect(shareLinkPreview.valid == true)
        #expect(shareLinkPreview.nodeCount == 1)
        #expect((shareLinkPreview.convertedYaml ?? "").contains("SG-Test"))

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-core-int-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        let inputURL = tmpDir.appendingPathComponent("input.yaml")
        let runtimeURL = tmpDir.appendingPathComponent("runtime.yaml")
        try rawYaml.write(to: inputURL, atomically: true, encoding: .utf8)

        var settings = AppSettings()
        settings.tunEnabled = false
        settings.bypassLan = false
        settings.bypassCn = false
        let opts = CoreRuntimeOptions(
            controllerAddress: "127.0.0.1:19091",
            controllerSecret: "abc123",
            settings: settings
        )

        try await manager.buildRuntimeYAML(inputURL: inputURL, outputURL: runtimeURL, options: opts, isEn: true)
        let validationError = try await manager.validateConfig(homeDir: tmpDir, configURL: runtimeURL)
        #expect(validationError == nil)
    }

    @Test("Hot-reloads running pomelo-core config in place and keeps core connected on invalid reload")
    func coreHotReloadEndToEnd() async throws {
        let manager = CoreProcessManager()
        guard manager.resolveCoreExecutableURL() != nil else {
            return
        }

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pomelo-core-reload-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        let yamlA = """
        mixed-port: 17910
        proxies:
          - name: "NodeA"
            type: ss
            server: 1.2.3.4
            port: 8388
            cipher: aes-128-gcm
            password: secret
        proxy-groups:
          - name: "GroupA"
            type: select
            proxies: [NodeA, DIRECT]
        rules:
          - MATCH,GroupA
        """
        let yamlB = """
        mixed-port: 17910
        proxies:
          - name: "NodeB"
            type: ss
            server: 5.6.7.8
            port: 8388
            cipher: aes-128-gcm
            password: secret
        proxy-groups:
          - name: "GroupB"
            type: select
            proxies: [NodeB, DIRECT]
        rules:
          - MATCH,GroupB
        """

        let inputA = tmpDir.appendingPathComponent("a.yaml")
        let inputB = tmpDir.appendingPathComponent("b.yaml")
        let runtimeA = tmpDir.appendingPathComponent("runtime-a.yaml")
        let runtimeB = tmpDir.appendingPathComponent("runtime-b.yaml")
        let invalidRuntime = tmpDir.appendingPathComponent("invalid.yaml")
        try yamlA.write(to: inputA, atomically: true, encoding: .utf8)
        try yamlB.write(to: inputB, atomically: true, encoding: .utf8)
        try ":\n\t[invalid".write(to: invalidRuntime, atomically: true, encoding: .utf8)

        let ctrlPort = CoreProcessManager.pickAvailablePort(preferred: nil)
        let ctrlAddr = "127.0.0.1:\(ctrlPort)"
        let secret = CoreProcessManager.generateControllerSecret()
        var settings = AppSettings()
        settings.tunEnabled = false
        settings.systemProxyEnabled = false
        settings.bypassLan = false
        settings.bypassCn = false
        settings.mixedPort = Int(CoreProcessManager.pickAvailablePort(preferred: nil))

        let opts = CoreRuntimeOptions(
            controllerAddress: ctrlAddr,
            controllerSecret: secret,
            settings: settings
        )
        try await manager.buildRuntimeYAML(inputURL: inputA, outputURL: runtimeA, options: opts, isEn: true)
        try await manager.buildRuntimeYAML(inputURL: inputB, outputURL: runtimeB, options: opts, isEn: true)

        let startState = await manager.start(
            homeDir: tmpDir,
            runtimeConfigURL: runtimeA,
            controllerAddress: ctrlAddr,
            controllerSecret: secret,
            systemProxyPort: nil
        )
        defer {
            manager.terminateSynchronously()
        }
        #expect(startState.status == .connected)

        let api = MihomoAPIClient(baseURL: ctrlAddr, secret: secret)
        let beforeProxies = try await api.getProxies()
        #expect(beforeProxies["NodeA"] != nil)
        #expect(beforeProxies["NodeB"] == nil)

        let reloadStart = Date()
        try await manager.reloadConfig(configURL: runtimeB)
        let reloadElapsed = Date().timeIntervalSince(reloadStart)
        #expect(reloadElapsed < 2.0)

        let afterProxies = try await api.getProxies()
        #expect(afterProxies["NodeB"] != nil)
        #expect(afterProxies["GroupB"] != nil)
        #expect(afterProxies["NodeA"] == nil)
        #expect(manager.getState().status == .connected)

        var invalidReloadThrew = false
        do {
            try await manager.reloadConfig(configURL: invalidRuntime)
        } catch {
            invalidReloadThrew = true
        }
        #expect(invalidReloadThrew == true)
        #expect(manager.getState().status == .connected)

        await manager.stop()
        #expect(manager.getState().status == .disconnected)
    }
}
