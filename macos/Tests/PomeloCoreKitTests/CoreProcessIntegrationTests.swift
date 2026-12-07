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
}
