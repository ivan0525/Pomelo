import Darwin
import Foundation

public enum MacUpdateIneligibilityReason: Equatable, Sendable {
    case notAppBundle
    case appTranslocated
    case readOnlyVolume
}

public enum MacUpdateTargetStatus: Equatable, Sendable {
    case eligible(targetAppURL: URL, requiresAdmin: Bool)
    case ineligible(MacUpdateIneligibilityReason)

    public var isEligible: Bool {
        if case .eligible = self { return true }
        return false
    }
}

public struct StagedMacUpdate: Equatable, Sendable {
    public let version: String
    public let bundleIdentifier: String
    public let stagingDirectory: URL
    public let stagedAppURL: URL
    public let installerURL: URL
    public let targetAppURL: URL
    public let requiresAdmin: Bool
    public let syncTunHelper: Bool
    public let expectedCoreSHA256: String?

    public var willRequestElevation: Bool {
        requiresAdmin || syncTunHelper
    }

    public init(
        version: String,
        bundleIdentifier: String,
        stagingDirectory: URL,
        stagedAppURL: URL,
        installerURL: URL,
        targetAppURL: URL,
        requiresAdmin: Bool,
        syncTunHelper: Bool,
        expectedCoreSHA256: String?
    ) {
        self.version = version
        self.bundleIdentifier = bundleIdentifier
        self.stagingDirectory = stagingDirectory
        self.stagedAppURL = stagedAppURL
        self.installerURL = installerURL
        self.targetAppURL = targetAppURL
        self.requiresAdmin = requiresAdmin
        self.syncTunHelper = syncTunHelper
        self.expectedCoreSHA256 = expectedCoreSHA256
    }

    public func cleanupStaging() {
        try? FileManager.default.removeItem(at: stagingDirectory)
    }
}

public enum MacUpdateInstallError: LocalizedError, Sendable {
    case unsupportedInstallerFormat(String)
    case extractionFailed(String)
    case appBundleNotFound
    case invalidAppBundle(String)
    case bundleIdentifierMismatch(expected: String, actual: String)
    case versionMismatch(expected: String, actual: String)
    case incompatibleMacOSVersion(required: String, current: String)
    case codeSignatureInvalid(String)
    case ineligibleTarget(MacUpdateIneligibilityReason)
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedInstallerFormat(let name):
            return "Unsupported macOS installer format: \(name)"
        case .extractionFailed(let detail):
            return "Failed to extract update package: \(detail)"
        case .appBundleNotFound:
            return "No application bundle was found inside the update package."
        case .invalidAppBundle(let detail):
            return "Invalid application bundle: \(detail)"
        case .bundleIdentifierMismatch(let expected, let actual):
            return "Bundle identifier mismatch (expected \(expected), got \(actual))."
        case .versionMismatch(let expected, let actual):
            return "Update version mismatch (expected \(expected), got \(actual))."
        case .incompatibleMacOSVersion(let required, let current):
            return "This update requires macOS \(required) or newer (current: \(current))."
        case .codeSignatureInvalid(let detail):
            return "Code signature verification failed: \(detail)"
        case .ineligibleTarget(.notAppBundle):
            return "Current process is not running from a packaged .app bundle."
        case .ineligibleTarget(.appTranslocated):
            return "App is running from a translocated read-only location."
        case .ineligibleTarget(.readOnlyVolume):
            return "App is running from a read-only volume."
        case .launchFailed(let detail):
            return "Failed to launch update helper: \(detail)"
        }
    }
}

public enum MacUpdateLaunchResult: Equatable, Sendable {
    case launched
    case cancelled
    case failed(String)
}

public enum MacPendingUpdateResult: Equatable, Sendable {
    case succeeded(version: String)
    case succeededWithTunWarning(version: String)
    case failed(version: String, message: String)
}

/// Handles extracting, validating, and atomically swapping the macOS `.app` bundle
/// via a detached shell helper so updates complete without manual DMG dragging.
public enum MacUpdateInstaller: Sendable {
    public static let statusFileName = "last-update-result.txt"
    public static let stagingPrefix = "staging-"
    public static let needAdminExitCode: Int32 = 42

    public static func evaluateTarget(
        bundleURL: URL = Bundle.main.bundleURL,
        currentUID: uid_t = getuid(),
        currentEUID: uid_t = geteuid()
    ) -> MacUpdateTargetStatus {
        let rawPath = bundleURL.standardizedFileURL.path
        let resolvedURL = bundleURL.standardizedFileURL.resolvingSymlinksInPath()
        let resolvedPath = resolvedURL.path

        var isDir: ObjCBool = false
        guard resolvedURL.pathExtension.lowercased() == "app",
              FileManager.default.fileExists(atPath: resolvedPath, isDirectory: &isDir),
              isDir.boolValue else {
            return .ineligible(.notAppBundle)
        }

        if rawPath.contains("/AppTranslocation/") || resolvedPath.contains("/AppTranslocation/") {
            return .ineligible(.appTranslocated)
        }

        if let values = try? resolvedURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]),
           values.volumeIsReadOnly == true {
            return .ineligible(.readOnlyVolume)
        }

        let requiresAdmin = needsAdminPrivileges(
            for: resolvedURL,
            currentUID: currentUID,
            currentEUID: currentEUID
        )
        return .eligible(targetAppURL: resolvedURL, requiresAdmin: requiresAdmin)
    }

    public static func needsAdminPrivileges(
        for targetAppURL: URL,
        currentUID: uid_t = getuid(),
        currentEUID: uid_t = geteuid()
    ) -> Bool {
        if currentEUID == 0 {
            return false
        }
        let parentURL = targetAppURL.deletingLastPathComponent()
        guard Darwin.access(parentURL.path, W_OK) == 0,
              Darwin.access(targetAppURL.path, W_OK) == 0 else {
            return true
        }
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: targetAppURL.path),
              let ownerId = (attrs[.ownerAccountID] as? NSNumber)?.uint32Value else {
            return true
        }
        return ownerId != currentUID
    }

    /// Extracts and validates the downloaded `.dmg` or `.zip` into an isolated `0700` staging directory.
    public static func prepareUpdate(
        installerURL: URL,
        updatesDirectory: URL,
        expectedVersion: String,
        targetBundleURL: URL = Bundle.main.bundleURL,
        expectedBundleIdentifier: String? = Bundle.main.bundleIdentifier,
        tunEnabled: Bool = false,
        tunHelperPath: String = TunPermissionService.helperBinaryPath,
        verifyCodeSignature: Bool = true
    ) async throws -> StagedMacUpdate {
        let work = Task.detached(priority: .userInitiated) {
            try prepareUpdateSync(
                installerURL: installerURL,
                updatesDirectory: updatesDirectory,
                expectedVersion: expectedVersion,
                targetBundleURL: targetBundleURL,
                expectedBundleIdentifier: expectedBundleIdentifier ?? "com.pomelo.macos",
                tunEnabled: tunEnabled,
                tunHelperPath: tunHelperPath,
                verifyCodeSignature: verifyCodeSignature
            )
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    private static func prepareUpdateSync(
        installerURL: URL,
        updatesDirectory: URL,
        expectedVersion: String,
        targetBundleURL: URL,
        expectedBundleIdentifier: String,
        tunEnabled: Bool,
        tunHelperPath: String,
        verifyCodeSignature: Bool
    ) throws -> StagedMacUpdate {
        let targetStatus = evaluateTarget(bundleURL: targetBundleURL)
        guard case .eligible(let targetAppURL, let requiresAdmin) = targetStatus else {
            if case .ineligible(let reason) = targetStatus {
                throw MacUpdateInstallError.ineligibleTarget(reason)
            }
            throw MacUpdateInstallError.ineligibleTarget(.notAppBundle)
        }

        let fm = FileManager.default
        try fm.createDirectory(at: updatesDirectory, withIntermediateDirectories: true)

        let stagingDir = updatesDirectory.appendingPathComponent(
            "\(stagingPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try fm.createDirectory(
            at: stagingDir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )

        var keepStaging = false
        defer {
            if !keepStaging {
                try? fm.removeItem(at: stagingDir)
            }
        }

        try Task.checkCancellation()

        let stagedAppURL = stagingDir.appendingPathComponent(targetAppURL.lastPathComponent, isDirectory: true)
        let ext = installerURL.pathExtension.lowercased()
        switch ext {
        case "dmg":
            try extractAppFromDMG(dmgURL: installerURL, destinationAppURL: stagedAppURL)
        case "zip":
            try extractAppFromZIP(zipURL: installerURL, stagingDir: stagingDir, destinationAppURL: stagedAppURL)
        default:
            throw MacUpdateInstallError.unsupportedInstallerFormat(installerURL.lastPathComponent)
        }

        try Task.checkCancellation()

        let metadata = try validateAppBundle(
            at: stagedAppURL,
            expectedBundleIdentifier: expectedBundleIdentifier,
            expectedVersion: expectedVersion,
            verifyCodeSignature: verifyCodeSignature
        )

        var syncTunHelper = false
        var expectedCoreSHA256: String?
        if tunEnabled, fm.fileExists(atPath: tunHelperPath) {
            let newCoreURL = stagedAppURL.appendingPathComponent("Contents/Resources/pomelo-core", isDirectory: false)
            if fm.isExecutableFile(atPath: newCoreURL.path) {
                let helperStatus = TunPermissionService.status(
                    bundledCoreURL: newCoreURL,
                    helperPath: tunHelperPath
                )
                if helperStatus == .needsUpdate {
                    expectedCoreSHA256 = try MacUpdateService.computeFileSHA256(url: newCoreURL)
                    syncTunHelper = true
                }
            }
        }

        keepStaging = true
        return StagedMacUpdate(
            version: metadata.version,
            bundleIdentifier: metadata.bundleIdentifier,
            stagingDirectory: stagingDir,
            stagedAppURL: stagedAppURL,
            installerURL: installerURL,
            targetAppURL: targetAppURL,
            requiresAdmin: requiresAdmin,
            syncTunHelper: syncTunHelper,
            expectedCoreSHA256: expectedCoreSHA256
        )
    }

    private struct ValidatedBundleMetadata {
        let bundleIdentifier: String
        let version: String
    }

    private static func validateAppBundle(
        at appURL: URL,
        expectedBundleIdentifier: String,
        expectedVersion: String,
        verifyCodeSignature: Bool
    ) throws -> ValidatedBundleMetadata {
        let fm = FileManager.default
        let resolvedAppRoot = appURL.standardizedFileURL.resolvingSymlinksInPath().path
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist", isDirectory: false)
        guard let infoData = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String: Any] else {
            throw MacUpdateInstallError.invalidAppBundle("Missing or unreadable Contents/Info.plist.")
        }

        if let packageType = plist["CFBundlePackageType"] as? String, packageType != "APPL" {
            throw MacUpdateInstallError.invalidAppBundle("Unexpected CFBundlePackageType: \(packageType).")
        }

        guard let bundleId = (plist["CFBundleIdentifier"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !bundleId.isEmpty else {
            throw MacUpdateInstallError.invalidAppBundle("Missing CFBundleIdentifier.")
        }
        guard bundleId == expectedBundleIdentifier else {
            throw MacUpdateInstallError.bundleIdentifierMismatch(expected: expectedBundleIdentifier, actual: bundleId)
        }

        guard let executableName = (plist["CFBundleExecutable"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !executableName.isEmpty,
              !executableName.contains("/") else {
            throw MacUpdateInstallError.invalidAppBundle("Missing or invalid CFBundleExecutable.")
        }

        let executableURL = appURL
            .appendingPathComponent("Contents/MacOS", isDirectory: true)
            .appendingPathComponent(executableName, isDirectory: false)
        let resolvedExecPath = executableURL.standardizedFileURL.resolvingSymlinksInPath().path
        guard resolvedExecPath.hasPrefix(resolvedAppRoot + "/"),
              fm.isExecutableFile(atPath: resolvedExecPath) else {
            throw MacUpdateInstallError.invalidAppBundle("Executable \(executableName) is missing or not executable.")
        }

        let rawVersion = (plist["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let normalizedActual = normalizeVersion(rawVersion)
        let normalizedExpected = normalizeVersion(expectedVersion)
        guard !normalizedActual.isEmpty else {
            throw MacUpdateInstallError.invalidAppBundle("Missing CFBundleShortVersionString.")
        }
        guard normalizedExpected.isEmpty || normalizedActual == normalizedExpected else {
            throw MacUpdateInstallError.versionMismatch(expected: normalizedExpected, actual: normalizedActual)
        }

        if let minOS = (plist["LSMinimumSystemVersion"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !minOS.isEmpty {
            let osVer = ProcessInfo.processInfo.operatingSystemVersion
            let currentOS = "\(osVer.majorVersion).\(osVer.minorVersion).\(osVer.patchVersion)"
            if !isVersion(currentOS, atLeast: minOS) {
                throw MacUpdateInstallError.incompatibleMacOSVersion(required: minOS, current: currentOS)
            }
        }

        if verifyCodeSignature {
            let res = runProcess(
                executable: "/usr/bin/codesign",
                arguments: ["--verify", "--deep", "--strict", appURL.path]
            )
            if res.exitCode != 0 {
                let detail = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                throw MacUpdateInstallError.codeSignatureInvalid(
                    detail.isEmpty ? "codesign exited with code \(res.exitCode)." : detail
                )
            }
        }

        return ValidatedBundleMetadata(bundleIdentifier: bundleId, version: normalizedActual)
    }

    private static func extractAppFromDMG(dmgURL: URL, destinationAppURL: URL) throws {
        let attach = runProcess(
            executable: "/usr/bin/hdiutil",
            arguments: ["attach", "-nobrowse", "-readonly", "-noverify", "-noautoopen", "-plist", dmgURL.path]
        )
        guard attach.exitCode == 0 else {
            let detail = attach.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MacUpdateInstallError.extractionFailed(
                detail.isEmpty ? "hdiutil attach failed (exit \(attach.exitCode))." : detail
            )
        }

        guard let parsed = parseHdiutilAttachPlist(attach.stdoutData) else {
            throw MacUpdateInstallError.extractionFailed("Unable to determine mounted DMG volume path.")
        }

        defer {
            let target = parsed.deviceNode ?? parsed.mountPoint
            let detach = runProcess(executable: "/usr/bin/hdiutil", arguments: ["detach", target, "-quiet"])
            if detach.exitCode != 0 {
                _ = runProcess(executable: "/usr/bin/hdiutil", arguments: ["detach", target, "-force", "-quiet"])
            }
        }

        let mountURL = URL(fileURLWithPath: parsed.mountPoint, isDirectory: true)
        guard let sourceAppURL = locateAppBundle(in: mountURL, preferredName: destinationAppURL.lastPathComponent) else {
            throw MacUpdateInstallError.appBundleNotFound
        }

        try copyBundleWithDitto(from: sourceAppURL, to: destinationAppURL)
    }

    private static func extractAppFromZIP(zipURL: URL, stagingDir: URL, destinationAppURL: URL) throws {
        let extractDir = stagingDir.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: extractDir) }

        let unzip = runProcess(
            executable: "/usr/bin/ditto",
            arguments: ["-x", "-k", zipURL.path, extractDir.path]
        )
        guard unzip.exitCode == 0 else {
            let detail = unzip.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MacUpdateInstallError.extractionFailed(
                detail.isEmpty ? "ditto unzip failed (exit \(unzip.exitCode))." : detail
            )
        }

        guard let sourceAppURL = locateAppBundle(in: extractDir, preferredName: destinationAppURL.lastPathComponent) else {
            throw MacUpdateInstallError.appBundleNotFound
        }

        try copyBundleWithDitto(from: sourceAppURL, to: destinationAppURL)
    }

    private static func copyBundleWithDitto(from sourceURL: URL, to destinationURL: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try? fm.removeItem(at: destinationURL)
        }
        let copy = runProcess(executable: "/usr/bin/ditto", arguments: [sourceURL.path, destinationURL.path])
        guard copy.exitCode == 0 else {
            let detail = copy.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MacUpdateInstallError.extractionFailed(
                detail.isEmpty ? "ditto copy failed (exit \(copy.exitCode))." : detail
            )
        }
    }

    internal static func parseHdiutilAttachPlist(_ data: Data) -> (deviceNode: String?, mountPoint: String)? {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = root["system-entities"] as? [[String: Any]] else {
            return nil
        }
        var topDevice: String?
        var mountPoint: String?
        for entity in entities {
            if topDevice == nil,
               let dev = entity["dev-entry"] as? String,
               !dev.isEmpty {
                topDevice = dev
            }
            if mountPoint == nil,
               let mp = entity["mount-point"] as? String,
               !mp.isEmpty {
                mountPoint = mp
            }
        }
        guard let mountPoint else { return nil }
        return (topDevice, mountPoint)
    }

    internal static func locateAppBundle(in rootDirectory: URL, preferredName: String) -> URL? {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]

        func directAppBundles(in dir: URL) -> [URL] {
            guard let items = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            ) else {
                return []
            }
            return items.filter { item in
                guard item.pathExtension.lowercased() == "app",
                      let values = try? item.resourceValues(forKeys: Set(keys)),
                      values.isDirectory == true,
                      values.isSymbolicLink != true else {
                    return false
                }
                return true
            }
        }

        let topApps = directAppBundles(in: rootDirectory)
        if let exact = topApps.first(where: { $0.lastPathComponent.caseInsensitiveCompare(preferredName) == .orderedSame }) {
            return exact
        }
        if topApps.count == 1 {
            return topApps[0]
        }
        if topApps.count > 1 {
            return nil
        }

        // Allow a single wrapper directory inside ZIP archives (ignoring __MACOSX).
        guard let children = try? fm.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        let subdirs = children.filter { item in
            guard item.lastPathComponent != "__MACOSX",
                  let values = try? item.resourceValues(forKeys: Set(keys)),
                  values.isDirectory == true,
                  values.isSymbolicLink != true else {
                return false
            }
            return true
        }
        guard subdirs.count == 1 else { return nil }
        let nestedApps = directAppBundles(in: subdirs[0])
        if let exact = nestedApps.first(where: { $0.lastPathComponent.caseInsensitiveCompare(preferredName) == .orderedSame }) {
            return exact
        }
        return nestedApps.count == 1 ? nestedApps[0] : nil
    }

    public static func normalizeVersion(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("v") {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    internal static func isVersion(_ candidate: String, atLeast minimum: String) -> Bool {
        let a = normalizeVersion(candidate).split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        let b = normalizeVersion(minimum).split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let lhs = i < a.count ? a[i] : 0
            let rhs = i < b.count ? b[i] : 0
            if lhs > rhs { return true }
            if lhs < rhs { return false }
        }
        return true
    }

    /// Spawns a detached helper script that waits for `parentPID` to exit, replaces `targetAppURL`,
    /// optionally syncs the SetUID TUN helper, writes a result file, and relaunches `targetAppURL`.
    public static func launchHelper(
        for staged: StagedMacUpdate,
        updatesDirectory: URL,
        adminPrompt: String,
        parentPID: pid_t = getpid(),
        launchUID: uid_t = getuid(),
        launchGID: gid_t = getgid(),
        tunHelperPath: String = TunPermissionService.helperBinaryPath,
        waitTimeoutSeconds: Int = 30
    ) async -> MacUpdateLaunchResult {
        await Task.detached(priority: .userInitiated) {
            launchHelperSync(
                for: staged,
                updatesDirectory: updatesDirectory,
                adminPrompt: adminPrompt,
                parentPID: parentPID,
                launchUID: launchUID,
                launchGID: launchGID,
                tunHelperPath: tunHelperPath,
                waitTimeoutSeconds: waitTimeoutSeconds
            )
        }.value
    }

    private static func launchHelperSync(
        for staged: StagedMacUpdate,
        updatesDirectory: URL,
        adminPrompt: String,
        parentPID: pid_t,
        launchUID: uid_t,
        launchGID: gid_t,
        tunHelperPath: String,
        waitTimeoutSeconds: Int
    ) -> MacUpdateLaunchResult {
        let fm = FileManager.default
        let statusFileURL = updatesDirectory.appendingPathComponent(statusFileName, isDirectory: false)
        let swapScriptURL = staged.stagingDirectory.appendingPathComponent("swap.sh", isDirectory: false)
        let logFileURL = staged.stagingDirectory.appendingPathComponent("update.log", isDirectory: false)
        let pidFileURL = staged.stagingDirectory.appendingPathComponent("helper.pid", isDirectory: false)
        try? fm.removeItem(at: statusFileURL)
        try? fm.removeItem(at: logFileURL)
        try? fm.removeItem(at: pidFileURL)

        let swapScript = buildSwapScript(
            staged: staged,
            statusFileURL: statusFileURL,
            logFileURL: logFileURL,
            parentPID: parentPID,
            launchUID: launchUID,
            launchGID: launchGID,
            tunHelperPath: tunHelperPath,
            waitTimeoutSeconds: waitTimeoutSeconds,
            pidFileURL: staged.willRequestElevation ? pidFileURL : nil
        )

        do {
            try swapScript.write(to: swapScriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: swapScriptURL.path)
        } catch {
            return .failed("Unable to write update script: \(error.localizedDescription)")
        }

        if staged.willRequestElevation {
            let shellCmd = buildDetachedLaunchCommand(
                scriptURL: swapScriptURL,
                arguments: ["--wait", "--relaunch"],
                logFileURL: logFileURL,
                pidFileURL: pidFileURL
            )
            let appleScript = """
            do shell script "\(TunPermissionService.appleScriptStringEscaped(shellCmd))" with administrator privileges with prompt "\(TunPermissionService.appleScriptStringEscaped(adminPrompt))"
            """
            let res = runOsascript(appleScript)
            if res.exitCode != 0 {
                if isUserCancelled(stderr: res.stderr) {
                    return .cancelled
                }
                let stderrDetail = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                let logDetail = readLogTail(logFileURL)
                let detail = [stderrDetail, logDetail].filter { !$0.isEmpty }.joined(separator: "\n")
                return .failed(detail.isEmpty ? "Administrator authorization or update helper startup failed." : detail)
            }
            return .launched
        }

        let runnerScriptURL = staged.stagingDirectory.appendingPathComponent("runner.sh", isDirectory: false)
        let runnerScript = buildUserRunnerScript(
            swapScriptURL: swapScriptURL,
            targetAppURL: staged.targetAppURL,
            statusFileURL: statusFileURL,
            version: staged.version,
            adminPrompt: adminPrompt,
            parentPID: parentPID,
            waitTimeoutSeconds: waitTimeoutSeconds,
            pidFileURL: pidFileURL
        )

        do {
            try runnerScript.write(to: runnerScriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: runnerScriptURL.path)
        } catch {
            return .failed("Unable to write update runner: \(error.localizedDescription)")
        }

        let launchCmd = buildDetachedLaunchCommand(
            scriptURL: runnerScriptURL,
            arguments: [],
            logFileURL: logFileURL,
            pidFileURL: pidFileURL
        )
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", launchCmd]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus != 0 {
                let logDetail = readLogTail(logFileURL)
                let fallback = "Update helper failed to start (code \(proc.terminationStatus))."
                return .failed(logDetail.isEmpty ? fallback : logDetail)
            }
            return .launched
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    internal static func buildDetachedLaunchCommand(
        scriptURL: URL,
        arguments: [String],
        logFileURL: URL,
        pidFileURL: URL
    ) -> String {
        let q = TunPermissionService.shellSingleQuoted
        let invocation = ([scriptURL.path] + arguments).map(q).joined(separator: " ")
        let logQ = q(logFileURL.path)
        let pidQ = q(pidFileURL.path)
        // Avoid `/usr/bin/nohup`: inside `com.apple.security.authtrampoline` (system
        // launchd domain), macOS `nohup` calls `_vprocmgr_detach_from_console` and
        // aborts with "can't detach from console: No such process" before exec'ing.
        return "trap '' HUP; (/bin/sh \(invocation) >>\(logQ) 2>&1 </dev/null &) </dev/null >/dev/null 2>&1; i=0; while [ ! -s \(pidQ) ] && [ \"$i\" -lt 40 ]; do /bin/sleep 0.05; i=$((i+1)); done; [ -s \(pidQ) ]"
    }

    private static func readLogTail(_ url: URL) -> String {
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return raw
            .split(whereSeparator: \.isNewline)
            .suffix(5)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    internal static func buildSwapScript(
        staged: StagedMacUpdate,
        statusFileURL: URL,
        logFileURL: URL,
        parentPID: pid_t,
        launchUID: uid_t,
        launchGID: gid_t,
        tunHelperPath: String,
        waitTimeoutSeconds: Int,
        pidFileURL: URL? = nil,
        relaunchCommandOverride: String? = nil
    ) -> String {
        let q = TunPermissionService.shellSingleQuoted
        let targetQ = q(staged.targetAppURL.path)
        let stagedAppQ = q(staged.stagedAppURL.path)
        let installerQ = q(staged.installerURL.path)
        let stagingDirQ = q(staged.stagingDirectory.path)
        let statusQ = q(statusFileURL.path)
        let logQ = q(logFileURL.path)
        let pidFileQ = q(pidFileURL?.path ?? "")
        let versionQ = q(staged.version.replacingOccurrences(of: "\n", with: " "))
        let tunPathQ = q(tunHelperPath)
        let tunDirQ = q(URL(fileURLWithPath: tunHelperPath).deletingLastPathComponent().path)
        let expectedCoreShaQ = q(staged.expectedCoreSHA256 ?? "")
        let syncTun = staged.syncTunHelper ? "1" : "0"
        let maxTicks = max(waitTimeoutSeconds * 10, 10)

        let relaunchBody: String
        if let override = relaunchCommandOverride {
            relaunchBody = override
        } else {
            relaunchBody = """
              if [ "$(/usr/bin/id -u)" -eq 0 ] && [ "$LAUNCH_UID" -ne 0 ]; then
                if ! /bin/launchctl asuser "$LAUNCH_UID" /usr/bin/sudo -n -H -u "#$LAUNCH_UID" /usr/bin/open "$TARGET_APP"; then
                  /bin/launchctl asuser "$LAUNCH_UID" /usr/bin/open "$TARGET_APP" || true
                fi
              else
                /usr/bin/open "$TARGET_APP" || true
              fi
            """
        }

        return """
        #!/bin/sh
        trap '' HUP
        PATH="/usr/bin:/bin:/usr/sbin:/sbin"
        PID_FILE=\(pidFileQ)
        if [ -n "$PID_FILE" ]; then
          printf '%s\\n' "$$" > "$PID_FILE" 2>/dev/null || true
        fi

        TARGET_APP=\(targetQ)
        STAGED_APP=\(stagedAppQ)
        INSTALLER_FILE=\(installerQ)
        STAGING_DIR=\(stagingDirQ)
        STATUS_FILE=\(statusQ)
        LOG_FILE=\(logQ)
        VERSION=\(versionQ)
        PARENT_PID=\(parentPID)
        LAUNCH_UID=\(launchUID)
        LAUNCH_GID=\(launchGID)
        SYNC_TUN=\(syncTun)
        TUN_HELPER_PATH=\(tunPathQ)
        TUN_HELPER_DIR=\(tunDirQ)
        EXPECTED_CORE_SHA=\(expectedCoreShaQ)
        MAX_TICKS=\(maxTicks)

        DO_WAIT=0
        DO_RELAUNCH=0
        for arg in "$@"; do
          case "$arg" in
            --wait) DO_WAIT=1 ;;
            --relaunch) DO_RELAUNCH=1 ;;
          esac
        done

        PARENT_DIR="$(/usr/bin/dirname "$TARGET_APP")"
        APP_NAME="$(/usr/bin/basename "$TARGET_APP")"
        NEW_TMP="$PARENT_DIR/.$APP_NAME.new.$$"
        BACKUP_TMP="$PARENT_DIR/.$APP_NAME.backup.$$"
        ERR_FILE="$STAGING_DIR/last-err.$$"

        log() {
          printf '[%s] %s\\n' "$(/bin/date '+%Y-%m-%d %H:%M:%S')" "$1"
        }

        fix_user_ownership() {
          if [ "$(/usr/bin/id -u)" -eq 0 ] && [ "$LAUNCH_UID" -ne 0 ]; then
            /usr/sbin/chown "$LAUNCH_UID:$LAUNCH_GID" "$1" 2>/dev/null || true
          fi
        }

        write_status() {
          kind="$1"
          detail="$2"
          {
            printf '%s\\n' "$kind"
            printf '%s\\n' "$VERSION"
            if [ -n "$detail" ]; then
              printf '%s\\n' "$detail"
            fi
          } > "$STATUS_FILE"
          /bin/chmod 644 "$STATUS_FILE" 2>/dev/null || true
          fix_user_ownership "$STATUS_FILE"
        }

        relaunch_app() {
          [ "$DO_RELAUNCH" -eq 1 ] || return 0
          log "Relaunching $TARGET_APP"
        \(relaunchBody)
        }

        is_permission_error() {
          /usr/bin/grep -qiE 'permission denied|operation not permitted' "$1" 2>/dev/null
        }

        cleanup_staging_artifacts() {
          /bin/rm -rf "$NEW_TMP" "$ERR_FILE" 2>/dev/null || true
          if [ "$(/usr/bin/id -u)" -eq 0 ] && [ "$LAUNCH_UID" -ne 0 ] && [ -d "$STAGING_DIR" ]; then
            /usr/sbin/chown -R "$LAUNCH_UID:$LAUNCH_GID" "$STAGING_DIR" 2>/dev/null || true
          fi
        }

        can_escalate() {
          [ "$(/usr/bin/id -u)" -ne 0 ] && [ "$DO_RELAUNCH" -eq 0 ]
        }

        fail() {
          code="$1"
          msg="$2"
          log "ERROR ($code): $msg"
          write_status "failed" "$msg"
          cleanup_staging_artifacts
          relaunch_app
          exit "$code"
        }

        if [ "$DO_WAIT" -eq 1 ] && [ "$PARENT_PID" -gt 1 ]; then
          log "Waiting for PID $PARENT_PID to exit..."
          ticks=0
          while /bin/kill -0 "$PARENT_PID" 2>/dev/null; do
            if [ "$ticks" -ge "$MAX_TICKS" ]; then
              log "Timed out waiting for PID $PARENT_PID; aborting swap."
              write_status "failed" "Timed out waiting for the previous Pomelo process to exit."
              cleanup_staging_artifacts
              exit 1
            fi
            /bin/sleep 0.1
            ticks=$((ticks + 1))
          done
        fi

        if [ ! -d "$STAGED_APP" ]; then
          fail 1 "Staged application bundle is missing."
        fi
        if [ ! -d "$TARGET_APP" ]; then
          fail 1 "Target application bundle is missing."
        fi

        ORIG_UID="$(/usr/bin/stat -f '%u' "$TARGET_APP" 2>/dev/null || echo '')"
        ORIG_GID="$(/usr/bin/stat -f '%g' "$TARGET_APP" 2>/dev/null || echo '')"

        /bin/rm -rf "$NEW_TMP" "$BACKUP_TMP" 2>/dev/null || true

        log "Copying staged bundle to $NEW_TMP"
        if ! /usr/bin/ditto "$STAGED_APP" "$NEW_TMP" 2>"$ERR_FILE"; then
          err_msg="$(/usr/bin/head -n 3 "$ERR_FILE" | /usr/bin/tr '\\n' ' ')"
          if can_escalate && is_permission_error "$ERR_FILE"; then
            log "Permission error during ditto: $err_msg"
            /bin/rm -rf "$NEW_TMP" "$ERR_FILE" 2>/dev/null || true
            exit \(needAdminExitCode)
          fi
          fail 1 "${err_msg:-Failed to copy staged application bundle.}"
        fi

        if [ "$(/usr/bin/id -u)" -eq 0 ] && [ -n "$ORIG_UID" ] && [ -n "$ORIG_GID" ]; then
          /usr/sbin/chown -R "$ORIG_UID:$ORIG_GID" "$NEW_TMP" 2>/dev/null || true
        fi

        log "Moving existing app to backup $BACKUP_TMP"
        if ! /bin/mv "$TARGET_APP" "$BACKUP_TMP" 2>"$ERR_FILE"; then
          err_msg="$(/usr/bin/head -n 3 "$ERR_FILE" | /usr/bin/tr '\\n' ' ')"
          /bin/rm -rf "$NEW_TMP" 2>/dev/null || true
          if can_escalate && is_permission_error "$ERR_FILE"; then
            log "Permission error moving existing app: $err_msg"
            /bin/rm -f "$ERR_FILE" 2>/dev/null || true
            exit \(needAdminExitCode)
          fi
          fail 1 "${err_msg:-Failed to replace existing application bundle.}"
        fi

        log "Promoting new app into $TARGET_APP"
        if ! /bin/mv "$NEW_TMP" "$TARGET_APP" 2>"$ERR_FILE"; then
          err_msg="$(/usr/bin/head -n 3 "$ERR_FILE" | /usr/bin/tr '\\n' ' ')"
          /bin/mv "$BACKUP_TMP" "$TARGET_APP" 2>/dev/null || true
          /bin/rm -rf "$NEW_TMP" 2>/dev/null || true
          if can_escalate && is_permission_error "$ERR_FILE"; then
            log "Permission error promoting new app: $err_msg"
            /bin/rm -f "$ERR_FILE" 2>/dev/null || true
            exit \(needAdminExitCode)
          fi
          fail 1 "${err_msg:-Failed to activate updated application bundle.}"
        fi

        /usr/bin/touch "$TARGET_APP" 2>/dev/null || true
        /bin/rm -rf "$BACKUP_TMP" 2>/dev/null || true

        STATUS_KIND="succeeded"
        if [ "$SYNC_TUN" -eq 1 ]; then
          NEW_CORE="$TARGET_APP/Contents/Resources/pomelo-core"
          if [ -x "$NEW_CORE" ] && [ -n "$EXPECTED_CORE_SHA" ]; then
            ACTUAL_SHA="$(/usr/bin/shasum -a 256 "$NEW_CORE" | /usr/bin/awk '{print $1}')"
            if [ "$ACTUAL_SHA" = "$EXPECTED_CORE_SHA" ]; then
              TUN_TMP="$TUN_HELPER_DIR/.pomelo-core.new.$$"
              if /bin/mkdir -p "$TUN_HELPER_DIR" \
                && /bin/cp -f "$NEW_CORE" "$TUN_TMP" \
                && /usr/sbin/chown root:wheel "$TUN_TMP" \
                && /bin/chmod 4755 "$TUN_TMP" \
                && /bin/mv -f "$TUN_TMP" "$TUN_HELPER_PATH"; then
                log "Updated privileged TUN helper at $TUN_HELPER_PATH"
              else
                /bin/rm -f "$TUN_TMP" 2>/dev/null || true
                log "Warning: failed to update TUN helper"
                STATUS_KIND="succeeded_tun_warning"
              fi
            else
              log "Warning: staged pomelo-core SHA mismatch; skipping TUN helper update"
              STATUS_KIND="succeeded_tun_warning"
            fi
          else
            STATUS_KIND="succeeded_tun_warning"
          fi
        fi

        /bin/rm -rf "$STAGED_APP" "$INSTALLER_FILE" 2>/dev/null || true
        write_status "$STATUS_KIND" ""
        cleanup_staging_artifacts
        log "Update to $VERSION finished with status $STATUS_KIND"
        relaunch_app
        exit 0
        """
    }

    internal static func buildUserRunnerScript(
        swapScriptURL: URL,
        targetAppURL: URL,
        statusFileURL: URL,
        version: String,
        adminPrompt: String,
        parentPID: pid_t,
        waitTimeoutSeconds: Int,
        pidFileURL: URL? = nil
    ) -> String {
        let q = TunPermissionService.shellSingleQuoted
        let swapQ = q(swapScriptURL.path)
        let targetQ = q(targetAppURL.path)
        let statusQ = q(statusFileURL.path)
        let pidFileQ = q(pidFileURL?.path ?? "")
        let versionQ = q(version.replacingOccurrences(of: "\n", with: " "))
        let elevatedCmd = TunPermissionService.appleScriptStringEscaped("/bin/sh \(swapQ)")
        let promptEscaped = TunPermissionService.appleScriptStringEscaped(adminPrompt)
        let appleScriptLine = "do shell script \"\(elevatedCmd)\" with administrator privileges with prompt \"\(promptEscaped)\""
        let appleScriptQ = q(appleScriptLine)
        let maxTicks = max(waitTimeoutSeconds * 10, 10)

        return """
        #!/bin/sh
        trap '' HUP
        PATH="/usr/bin:/bin:/usr/sbin:/sbin"
        PID_FILE=\(pidFileQ)
        if [ -n "$PID_FILE" ]; then
          printf '%s\\n' "$$" > "$PID_FILE" 2>/dev/null || true
        fi

        SWAP_SCRIPT=\(swapQ)
        TARGET_APP=\(targetQ)
        STATUS_FILE=\(statusQ)
        VERSION=\(versionQ)
        PARENT_PID=\(parentPID)
        MAX_TICKS=\(maxTicks)

        if [ "$PARENT_PID" -gt 1 ]; then
          ticks=0
          while /bin/kill -0 "$PARENT_PID" 2>/dev/null; do
            if [ "$ticks" -ge "$MAX_TICKS" ]; then
              printf 'failed\\n%s\\nTimed out waiting for the previous Pomelo process to exit.\\n' "$VERSION" > "$STATUS_FILE"
              exit 1
            fi
            /bin/sleep 0.1
            ticks=$((ticks + 1))
          done
        fi

        /bin/sh "$SWAP_SCRIPT"
        rc=$?

        if [ "$rc" -eq \(needAdminExitCode) ]; then
          err_out="$(/usr/bin/osascript -e \(appleScriptQ) 2>&1)"
          rc=$?
          if [ "$rc" -ne 0 ] && [ ! -s "$STATUS_FILE" ]; then
            printf 'failed\\n%s\\n%s\\n' "$VERSION" "${err_out:-Administrator authorization was cancelled or failed.}" > "$STATUS_FILE"
          fi
        fi

        /usr/bin/open "$TARGET_APP" || true
        exit "$rc"
        """
    }

    /// Reads and clears any pending update result written by the detached helper script,
    /// and prunes leftover staging directories.
    public static func consumePendingResult(
        updatesDirectory: URL,
        currentVersion: String = MacUpdateService.currentBundleVersion()
    ) -> MacPendingUpdateResult? {
        let fm = FileManager.default
        let statusURL = updatesDirectory.appendingPathComponent(statusFileName, isDirectory: false)
        var result: MacPendingUpdateResult?

        if let raw = try? String(contentsOf: statusURL, encoding: .utf8) {
            try? fm.removeItem(at: statusURL)
            let lines = raw.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            let kind = lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let version = lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let detail = lines.count > 2
                ? lines.dropFirst(2).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                : ""

            let normalizedCurrent = normalizeVersion(currentVersion)
            let normalizedTarget = normalizeVersion(version)

            switch kind {
            case "succeeded":
                if !normalizedTarget.isEmpty && !isVersion(normalizedCurrent, atLeast: normalizedTarget) {
                    result = .failed(
                        version: normalizedTarget,
                        message: "Restarted on v\(normalizedCurrent) instead of v\(normalizedTarget)."
                    )
                } else {
                    result = .succeeded(version: normalizedTarget.isEmpty ? normalizedCurrent : normalizedTarget)
                }
            case "succeeded_tun_warning":
                if !normalizedTarget.isEmpty && !isVersion(normalizedCurrent, atLeast: normalizedTarget) {
                    result = .failed(
                        version: normalizedTarget,
                        message: "Restarted on v\(normalizedCurrent) instead of v\(normalizedTarget)."
                    )
                } else {
                    result = .succeededWithTunWarning(version: normalizedTarget.isEmpty ? normalizedCurrent : normalizedTarget)
                }
            case "failed":
                result = .failed(
                    version: normalizedTarget,
                    message: detail.isEmpty ? "Unknown installer error." : detail
                )
            default:
                break
            }
        }

        let pruneAll: Bool
        let retentionSeconds: TimeInterval
        switch result {
        case .succeeded, .succeededWithTunWarning:
            pruneAll = true
            retentionSeconds = 0
        case .failed:
            // Preserve update.log briefly for inspection when a swap fails.
            pruneAll = false
            retentionSeconds = 24 * 3600
        case nil:
            pruneAll = false
            retentionSeconds = 600
        }
        pruneStagingDirectories(in: updatesDirectory, removeAll: pruneAll, olderThan: retentionSeconds)

        return result
    }

    private static func pruneStagingDirectories(in updatesDirectory: URL, removeAll: Bool, olderThan: TimeInterval) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: updatesDirectory,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let cutoff = Date().addingTimeInterval(-olderThan)
        for item in items where item.lastPathComponent.hasPrefix(stagingPrefix) {
            if removeAll {
                try? fm.removeItem(at: item)
                continue
            }
            if let values = try? item.resourceValues(forKeys: [.contentModificationDateKey]),
               let modified = values.contentModificationDate,
               modified < cutoff {
                try? fm.removeItem(at: item)
            }
        }
    }

    private static func isUserCancelled(stderr: String) -> Bool {
        let lower = stderr.lowercased()
        return lower.contains("-128") || lower.contains("user canceled") || lower.contains("user cancelled")
    }

    private static func runOsascript(_ script: String) -> (exitCode: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-"]

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }

        if let data = script.data(using: .utf8) {
            inPipe.fileHandleForWriting.write(data)
        }
        try? inPipe.fileHandleForWriting.close()

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        return (
            proc.terminationStatus,
            String(data: outData, encoding: .utf8) ?? "",
            String(data: errData, encoding: .utf8) ?? ""
        )
    }

    private static func runProcess(
        executable: String,
        arguments: [String]
    ) -> (exitCode: Int32, stdoutData: Data, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        proc.standardInput = FileHandle.nullDevice

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, Data(), error.localizedDescription)
        }

        // Drain stdout and stderr concurrently to avoid pipe deadlocks on large outputs.
        let group = DispatchGroup()
        let outBox = LockedDataBox()
        let errBox = LockedDataBox()

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outBox.set(outPipe.fileHandleForReading.readDataToEndOfFile())
            group.leave()
        }
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errBox.set(errPipe.fileHandleForReading.readDataToEndOfFile())
            group.leave()
        }

        proc.waitUntilExit()
        group.wait()

        return (
            proc.terminationStatus,
            outBox.get(),
            String(data: errBox.get(), encoding: .utf8) ?? ""
        )
    }
}

private final class LockedDataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func set(_ value: Data) {
        lock.lock()
        data = value
        lock.unlock()
    }

    func get() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}
