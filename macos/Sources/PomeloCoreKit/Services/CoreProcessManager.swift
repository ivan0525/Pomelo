import Darwin
import Foundation
import Security

public struct CoreAdBlockOptions: Codable, Sendable, Equatable {
    public let enabled: Bool
    public let preset: String
    public let allowlist: [String]
    public let rejectAction: String
    public let ruleSetUrl: String
    public let ruleSetPath: String

    public init(
        enabled: Bool,
        preset: String,
        allowlist: [String],
        rejectAction: String,
        ruleSetUrl: String,
        ruleSetPath: String
    ) {
        self.enabled = enabled
        self.preset = preset
        self.allowlist = allowlist
        self.rejectAction = rejectAction
        self.ruleSetUrl = ruleSetUrl
        self.ruleSetPath = ruleSetPath
    }

    public init(
        config: AdBlockConfig,
        ruleSetUrl: String? = nil,
        ruleSetPath: String? = nil
    ) {
        self.enabled = config.enabled
        self.preset = config.preset.rawValue
        self.allowlist = AdBlockConfig.normalizeAllowlist(config.allowlist)
        self.rejectAction = config.rejectAction.rawValue
        self.ruleSetUrl = ruleSetUrl ?? config.preset.primaryURL
        self.ruleSetPath = ruleSetPath ?? config.preset.relativePath
    }
}

public enum CoreProcessError: LocalizedError, Sendable {
    case binaryNotFound
    case commandFailed(String)
    case invalidOutput(String)
    case startupTimeout(String)

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound:
            return "pomelo-core binary not found. Run ./core/scripts/build_macos.sh first."
        case .commandFailed(let msg), .invalidOutput(let msg), .startupTimeout(let msg):
            return msg
        }
    }
}

private struct CoreEventPayload: Decodable {
    let event: String
    let version: String?
    let controller: String?
    let message: String?
    let enabled: Bool?
}

/// Manages `pomelo-core` CLI invocations and the long-running sidecar process.
public final class CoreProcessManager: @unchecked Sendable {
    private let explicitBinaryPath: String?
    private let lock = NSLock()

    private var activeProcess: Process?
    private var stdinPipe: Pipe?
    private var stdoutReadHandle: FileHandle?
    private var stderrReadHandle: FileHandle?
    private var stdoutBuffer = Data()
    private var recentStderr: [String] = []
    private var isStopping = false
    private var activeControllerAddress: String?
    private var activeControllerSecret: String?
    private var currentState = VpnState()
    private var stateContinuations: [UUID: AsyncStream<VpnState>.Continuation] = [:]
    private var reloadWaiters: [UUID: CheckedContinuation<Void, Error>] = [:]
    private var startupWaiters: [UUID: CheckedContinuation<VpnState, Never>] = [:]
    private var terminationWaiters: [UUID: CheckedContinuation<Void, Never>] = [:]

    public init(binaryPath: String? = nil) {
        self.explicitBinaryPath = binaryPath
    }

    public func resolveCoreExecutableURL() -> URL? {
        let fm = FileManager.default
        if let explicitBinaryPath, !explicitBinaryPath.isEmpty,
           fm.isExecutableFile(atPath: explicitBinaryPath) {
            return URL(fileURLWithPath: explicitBinaryPath)
        }

        var candidates: [URL] = []
        if let resURL = Bundle.main.resourceURL {
            candidates.append(resURL.appendingPathComponent("pomelo-core", isDirectory: false))
        }
        if let execURL = Bundle.main.executableURL {
            let dir = execURL.deletingLastPathComponent()
            candidates.append(dir.appendingPathComponent("pomelo-core", isDirectory: false))
        }
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        candidates.append(cwd.appendingPathComponent("Resources/pomelo-core", isDirectory: false))
        candidates.append(cwd.appendingPathComponent("macos/Resources/pomelo-core", isDirectory: false))
        candidates.append(cwd.appendingPathComponent("../macos/Resources/pomelo-core", isDirectory: false))

        let bundleFile = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Services
            .deletingLastPathComponent() // PomeloCoreKit
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // macos
        candidates.append(bundleFile.appendingPathComponent("Resources/pomelo-core", isDirectory: false))

        for url in candidates where fm.isExecutableFile(atPath: url.path) {
            return url
        }
        return nil
    }

    public func watchVpnState() -> AsyncStream<VpnState> {
        let id = UUID()
        return AsyncStream { continuation in
            lock.lock()
            stateContinuations[id] = continuation
            let snapshot = currentState
            lock.unlock()
            continuation.yield(snapshot)
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.stateContinuations.removeValue(forKey: id)
                self.lock.unlock()
            }
        }
    }

    public func getState() -> VpnState {
        lock.lock()
        defer { lock.unlock() }
        return currentState
    }

    private func emitState(_ next: VpnState) {
        lock.lock()
        currentState = next
        let continuations = Array(stateContinuations.values)
        var readyWaiters: [CheckedContinuation<VpnState, Never>] = []
        if next.status == .connected || next.status == .error {
            readyWaiters = Array(startupWaiters.values)
            startupWaiters.removeAll()
        }
        lock.unlock()
        for cont in continuations {
            cont.yield(next)
        }
        for waiter in readyWaiters {
            waiter.resume(returning: next)
        }
    }

    private func resolveReloadWaiters(with result: Result<Void, Error>) {
        let waiters: [CheckedContinuation<Void, Error>] = lock.withLock {
            let values = Array(reloadWaiters.values)
            reloadWaiters.removeAll()
            return values
        }
        for waiter in waiters {
            waiter.resume(with: result)
        }
    }

    private func resolveTerminationWaiters() {
        let waiters: [CheckedContinuation<Void, Never>] = lock.withLock {
            let values = Array(terminationWaiters.values)
            terminationWaiters.removeAll()
            return values
        }
        for waiter in waiters {
            waiter.resume()
        }
    }

    // MARK: - One-shot CLI subcommands

    public func getCoreVersion() async -> String? {
        guard let res = try? await runOneShot(arguments: ["version"]), res.exitCode == 0 else {
            return nil
        }
        struct VersionRes: Decodable { let version: String }
        return (try? JSONDecoder().decode(VersionRes.self, from: res.stdout))?.version
    }

    public func isElevated() async -> Bool {
        if geteuid() == 0 {
            return true
        }
        guard let res = try? await runOneShot(arguments: ["is-admin"]), res.exitCode == 0 else {
            return false
        }
        struct AdminRes: Decodable { let isAdmin: Bool }
        return (try? JSONDecoder().decode(AdminRes.self, from: res.stdout))?.isAdmin ?? false
    }

    public func inspectConfig(content: String, isEn: Bool) async throws -> ParsedProxiesPreview {
        var args = ["inspect-config", "--input", "-"]
        if isEn { args.append("--en") }
        let inputData = Data(content.utf8)
        let res = try await runOneShot(arguments: args, stdinData: inputData)
        guard let decoded = try? JSONDecoder().decode(ParsedProxiesPreview.self, from: res.stdout) else {
            let errText = String(data: res.stderr, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw CoreProcessError.invalidOutput(errText?.isEmpty == false ? errText! : "Failed to parse inspect-config JSON")
        }
        return decoded
    }

    public func buildRuntimeYAML(
        inputURL: URL,
        outputURL: URL,
        options: CoreRuntimeOptions,
        isEn: Bool
    ) async throws {
        let optsData = try JSONEncoder().encode(options)
        guard let optsJSON = String(data: optsData, encoding: .utf8) else {
            throw CoreProcessError.commandFailed("Failed to encode runtime options")
        }
        var args = [
            "build-runtime",
            "--input", inputURL.path,
            "--output", outputURL.path,
            "--options", optsJSON,
        ]
        if isEn { args.append("--en") }
        let res = try await runOneShot(arguments: args)
        if res.exitCode != 0 {
            let errMsg = String(data: res.stderr, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw CoreProcessError.commandFailed(errMsg?.isEmpty == false ? errMsg! : "build-runtime exited with code \(res.exitCode)")
        }
    }

    public func validateConfig(homeDir: URL, configURL: URL) async throws -> String? {
        let res = try await runOneShot(arguments: [
            "validate",
            "--home", homeDir.path,
            "--config", configURL.path,
        ])
        if res.exitCode == 0 {
            return nil
        }
        let errText = String(data: res.stderr, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let outText = String(data: res.stdout, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (errText?.isEmpty == false ? errText : outText) ?? "Validation failed (exit \(res.exitCode))"
    }

    public func clearStaleLoopbackSystemProxy() async {
        _ = try? await runOneShot(arguments: ["sysproxy", "clear", "--only-loopback"])
    }

    private func runOneShot(arguments: [String], stdinData: Data? = nil) async throws -> (exitCode: Int32, stdout: Data, stderr: Data) {
        guard let binURL = resolveCoreExecutableURL() else {
            throw CoreProcessError.binaryNotFound
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = binURL
                proc.arguments = arguments
                proc.currentDirectoryURL = binURL.deletingLastPathComponent()

                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe

                var inPipe: Pipe?
                if stdinData != nil {
                    let p = Pipe()
                    proc.standardInput = p
                    inPipe = p
                }

                do {
                    try proc.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                if let inPipe, let stdinData {
                    inPipe.fileHandleForWriting.write(stdinData)
                    try? inPipe.fileHandleForWriting.close()
                }

                let stdoutData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let stderrData = errPipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
                continuation.resume(returning: (proc.terminationStatus, stdoutData, stderrData))
            }
        }
    }

    // MARK: - Long-running daemon control

    public func start(
        homeDir: URL,
        runtimeConfigURL: URL,
        controllerAddress: String,
        controllerSecret: String,
        systemProxyPort: Int?,
        usePrivilegedHelper: Bool = false
    ) async -> VpnState {
        await stop()

        let bundledURL = resolveCoreExecutableURL()
        let resolvedURL: URL?
        if usePrivilegedHelper,
           TunPermissionService.status(bundledCoreURL: bundledURL) == .authorized {
            resolvedURL = URL(fileURLWithPath: TunPermissionService.helperBinaryPath)
        } else {
            resolvedURL = bundledURL
        }

        guard let binURL = resolvedURL else {
            let err = VpnState(
                status: .error,
                errorMessage: CoreProcessError.binaryNotFound.localizedDescription
            )
            emitState(err)
            return err
        }

        lock.withLock {
            isStopping = false
            stdoutBuffer.removeAll()
            recentStderr.removeAll()
            activeControllerAddress = controllerAddress
            activeControllerSecret = controllerSecret
        }

        emitState(VpnState(status: .connecting))

        var args = [
            "run",
            "--home", homeDir.path,
            "--config", runtimeConfigURL.path,
            "--controller", controllerAddress,
            "--secret", controllerSecret,
            "--watch-stdin",
        ]
        if let port = systemProxyPort {
            args.append(contentsOf: ["--sysproxy", "127.0.0.1:\(port)"])
        }

        let proc = Process()
        proc.executableURL = binURL
        proc.arguments = args
        proc.currentDirectoryURL = binURL.deletingLastPathComponent()

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        lock.withLock {
            activeProcess = proc
            stdinPipe = inPipe
            stdoutReadHandle = outPipe.fileHandleForReading
            stderrReadHandle = errPipe.fileHandleForReading
        }

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self else { return }
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self.consumeStdoutData(data)
        }

        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self else { return }
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self.consumeStderrData(data)
        }

        proc.terminationHandler = { [weak self] terminated in
            guard let self else { return }
            self.handleProcessExit(terminated)
        }

        do {
            try proc.run()
        } catch {
            clearProcessHandles(proc)
            let err = VpnState(status: .error, errorMessage: "Failed to start pomelo-core: \(error.localizedDescription)")
            emitState(err)
            return err
        }

        let resultState: VpnState = await withCheckedContinuation { continuation in
            let waiterId = UUID()
            var immediate: VpnState?
            lock.withLock {
                if currentState.status == .connected || currentState.status == .error {
                    immediate = currentState
                } else {
                    startupWaiters[waiterId] = continuation
                }
            }
            if let immediate {
                continuation.resume(returning: immediate)
                return
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 8.0) { [weak self] in
                guard let self else { return }
                let timedOutWaiter: CheckedContinuation<VpnState, Never>? = self.lock.withLock {
                    self.startupWaiters.removeValue(forKey: waiterId)
                }
                if let timedOutWaiter {
                    timedOutWaiter.resume(returning: self.getState())
                }
            }
        }

        if resultState.status == .connecting {
            let err = VpnState(status: .error, errorMessage: "Timed out waiting for pomelo-core startup.")
            emitState(err)
            await stop()
            return err
        }
        return resultState
    }

    private func consumeStdoutData(_ data: Data) {
        lock.lock()
        stdoutBuffer.append(data)
        var lines: [String] = []
        while let newlineIndex = stdoutBuffer.firstIndex(of: 0x0A) {
            let lineData = stdoutBuffer.subdata(in: 0..<newlineIndex)
            stdoutBuffer.removeSubrange(0...newlineIndex)
            if let line = String(data: lineData, encoding: .utf8) {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    lines.append(trimmed)
                }
            }
        }
        let addr = activeControllerAddress
        let secret = activeControllerSecret
        lock.unlock()

        for line in lines {
            guard let payloadData = line.data(using: .utf8),
                  let ev = try? JSONDecoder().decode(CoreEventPayload.self, from: payloadData) else {
                continue
            }
            switch ev.event {
            case "connected":
                emitState(
                    VpnState(
                        status: .connected,
                        startedAt: Date(),
                        controllerAddress: ev.controller ?? addr,
                        controllerSecret: secret,
                        coreVersion: ev.version
                    )
                )
            case "error":
                emitState(
                    VpnState(
                        status: .error,
                        errorMessage: ev.message ?? "Unknown pomelo-core error"
                    )
                )
            case "reloaded":
                resolveReloadWaiters(with: .success(()))
            case "reload_error":
                resolveReloadWaiters(
                    with: .failure(
                        CoreProcessError.commandFailed(ev.message ?? "Failed to reload pomelo-core config")
                    )
                )
            case "stopped":
                emitState(VpnState(status: .disconnected))
            default:
                break
            }
        }
    }

    private func consumeStderrData(_ data: Data) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        let lines = text.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return }

        lock.lock()
        recentStderr.append(contentsOf: lines)
        if recentStderr.count > 20 {
            recentStderr.removeFirst(recentStderr.count - 20)
        }
        lock.unlock()
    }

    private func handleProcessExit(_ terminated: Process) {
        lock.lock()
        guard activeProcess === terminated else {
            lock.unlock()
            return
        }
        let stopping = isStopping
        let lastErr = recentStderr.last
        let currentStatus = currentState.status
        lock.unlock()

        clearProcessHandles(terminated)
        resolveReloadWaiters(
            with: .failure(
                CoreProcessError.commandFailed(lastErr ?? "pomelo-core exited during reload")
            )
        )
        resolveTerminationWaiters()

        if stopping || currentStatus == .disconnected {
            emitState(VpnState(status: .disconnected))
        } else if currentStatus != .error {
            let detail = lastErr ?? "pomelo-core exited unexpectedly (code \(terminated.terminationStatus))"
            emitState(VpnState(status: .error, errorMessage: detail))
        }
    }

    private func clearProcessHandles(_ proc: Process) {
        lock.lock()
        if activeProcess === proc {
            stdoutReadHandle?.readabilityHandler = nil
            stderrReadHandle?.readabilityHandler = nil
            stdoutReadHandle = nil
            stderrReadHandle = nil
            stdinPipe = nil
            activeProcess = nil
        }
        lock.unlock()
    }

    @discardableResult
    public func sendLiveCommand(_ payload: [String: Any]) -> Bool {
        lock.lock()
        let pipe = stdinPipe
        let running = activeProcess?.isRunning == true
        lock.unlock()
        guard running, let pipe,
              let jsonData = try? JSONSerialization.data(withJSONObject: payload),
              var line = String(data: jsonData, encoding: .utf8) else {
            return false
        }
        line.append("\n")
        guard let data = line.data(using: .utf8) else { return false }
        do {
            try pipe.fileHandleForWriting.write(contentsOf: data)
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    public func setSystemProxyLive(enabled: Bool, port: Int) -> Bool {
        sendLiveCommand([
            "cmd": "sysproxy",
            "enable": enabled,
            "server": "127.0.0.1:\(port)",
        ])
    }

    public func reloadConfig(configURL: URL, timeoutSeconds: TimeInterval = 8.0) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let waiterId = UUID()
            let canReload = lock.withLock { () -> Bool in
                guard activeProcess?.isRunning == true, stdinPipe != nil else {
                    return false
                }
                reloadWaiters[waiterId] = continuation
                return true
            }
            guard canReload else {
                continuation.resume(throwing: CoreProcessError.commandFailed("pomelo-core is not running"))
                return
            }

            let sent = sendLiveCommand([
                "cmd": "reload",
                "config": configURL.path,
            ])
            guard sent else {
                let removed = lock.withLock { reloadWaiters.removeValue(forKey: waiterId) }
                removed?.resume(throwing: CoreProcessError.commandFailed("Failed to write reload command to pomelo-core"))
                return
            }

            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + timeoutSeconds) { [weak self] in
                guard let self else { return }
                let timedOut = self.lock.withLock { self.reloadWaiters.removeValue(forKey: waiterId) }
                timedOut?.resume(throwing: CoreProcessError.startupTimeout("Timed out waiting for pomelo-core reload."))
            }
        }
    }

    public func stop() async {
        let (proc, pipe): (Process?, Pipe?) = lock.withLock {
            isStopping = true
            let p = activeProcess
            let sp = stdinPipe
            return (p, sp)
        }

        guard let proc else {
            emitState(VpnState(status: .disconnected))
            return
        }

        _ = sendLiveCommand(["cmd": "stop"])
        // Close stdin immediately to trigger `--watch-stdin` EOF even for SetUID-root helpers
        // that a non-root parent cannot signal with SIGTERM.
        try? pipe?.fileHandleForWriting.close()

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let waiterId = UUID()
            let alreadyExited = lock.withLock { () -> Bool in
                if activeProcess !== proc || !proc.isRunning {
                    return true
                }
                terminationWaiters[waiterId] = continuation
                return false
            }
            if alreadyExited {
                clearProcessHandles(proc)
                continuation.resume()
                return
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 8.0) { [weak self] in
                guard let self else { return }
                let stillWaiting = self.lock.withLock { self.terminationWaiters.removeValue(forKey: waiterId) }
                guard let stillWaiting else { return }
                if proc.isRunning {
                    proc.terminate()
                    let killDeadline = Date().addingTimeInterval(1.0)
                    while proc.isRunning && Date() < killDeadline {
                        Thread.sleep(forTimeInterval: 0.02)
                    }
                    if proc.isRunning {
                        kill(proc.processIdentifier, SIGKILL)
                    }
                }
                self.clearProcessHandles(proc)
                stillWaiting.resume()
            }
        }
        resolveReloadWaiters(with: .failure(CoreProcessError.commandFailed("pomelo-core stopped")))
        emitState(VpnState(status: .disconnected))
    }

    /// Blocking best-effort shutdown safe to call inside `applicationWillTerminate`.
    public func terminateSynchronously() {
        lock.lock()
        isStopping = true
        let proc = activeProcess
        let pipe = stdinPipe
        lock.unlock()

        guard let proc, proc.isRunning else { return }
        _ = sendLiveCommand(["cmd": "stop"])
        try? pipe?.fileHandleForWriting.close()
        let deadline = Date().addingTimeInterval(2.5)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.04)
        }
        if proc.isRunning {
            proc.terminate()
            let termDeadline = Date().addingTimeInterval(0.6)
            while proc.isRunning && Date() < termDeadline {
                Thread.sleep(forTimeInterval: 0.04)
            }
        }
        clearProcessHandles(proc)
    }

    // MARK: - Utilities

    public static func pickAvailablePort(preferred: UInt16? = nil) -> UInt16 {
        if let preferred, preferred >= 1024, canBindLoopback(port: preferred) {
            return preferred
        }
        return bindEphemeralLoopbackPort() ?? 19090
    }

    private static func canBindLoopback(port: UInt16) -> Bool {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        var reuse: Int32 = 1
        Darwin.setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        return withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }

    private static func bindEphemeralLoopbackPort() -> UInt16? {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else { return nil }
        var outAddr = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafeMutablePointer(to: &outAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(fd, $0, &len)
            }
        }
        guard ok == 0 else { return nil }
        return UInt16(bigEndian: outAddr.sin_port)
    }

    public static func generateControllerSecret(length: Int = 32) -> String {
        let charset = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var bytes = [UInt8](repeating: 0, count: length)
        let status = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        if status == errSecSuccess {
            return String(bytes.map { charset[Int($0) % charset.count] })
        }
        return String((0..<length).map { _ in charset.randomElement()! })
    }
}
