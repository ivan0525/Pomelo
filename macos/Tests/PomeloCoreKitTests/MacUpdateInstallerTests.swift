import Darwin
import Foundation
import Testing
@testable import PomeloCoreKit

@Suite("MacUpdateInstaller")
struct MacUpdateInstallerTests {
    private static func makeTempDir(prefix: String = "pomelo-inst-test") throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @discardableResult
    private static func run(_ executable: String, _ arguments: [String]) throws -> (Int32, String, String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        proc.standardInput = FileHandle.nullDevice
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        try proc.run()
        let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        proc.waitUntilExit()
        return (proc.terminationStatus, out, err)
    }

    @discardableResult
    private static func makeFakeApp(
        at appURL: URL,
        bundleId: String = "com.pomelo.macos",
        version: String = "1.2.0",
        minSystemVersion: String = "15.0",
        marker: String = "v1.2.0",
        sign: Bool = false
    ) throws -> URL {
        let fm = FileManager.default
        let macOSDir = appURL.appendingPathComponent("Contents/MacOS", isDirectory: true)
        let resDir = appURL.appendingPathComponent("Contents/Resources", isDirectory: true)
        try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: resDir, withIntermediateDirectories: true)

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleExecutable</key>
            <string>Pomelo</string>
            <key>CFBundleIdentifier</key>
            <string>\(bundleId)</string>
            <key>CFBundleName</key>
            <string>Pomelo</string>
            <key>CFBundlePackageType</key>
            <string>APPL</string>
            <key>CFBundleShortVersionString</key>
            <string>\(version)</string>
            <key>CFBundleVersion</key>
            <string>1</string>
            <key>LSMinimumSystemVersion</key>
            <string>\(minSystemVersion)</string>
        </dict>
        </plist>
        """
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist", isDirectory: false)
        try plist.write(to: infoURL, atomically: true, encoding: .utf8)

        let execURL = macOSDir.appendingPathComponent("Pomelo", isDirectory: false)
        try "#!/bin/sh\necho \(marker)\n".write(to: execURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: execURL.path)

        let markerURL = resDir.appendingPathComponent("marker.txt", isDirectory: false)
        try marker.write(to: markerURL, atomically: true, encoding: .utf8)

        if sign {
            let (code, _, err) = try run("/usr/bin/codesign", ["--force", "--deep", "--sign", "-", appURL.path])
            #expect(code == 0, "codesign failed: \(err)")
        }
        return appURL
    }

    @Test("Evaluates target eligibility and admin requirements")
    func evaluateTargetEligibility() throws {
        let root = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(MacUpdateInstaller.evaluateTarget(bundleURL: root) == .ineligible(.notAppBundle))

        let appDir = root.appendingPathComponent("Apps", isDirectory: true)
        let appURL = appDir.appendingPathComponent("Pomelo.app", isDirectory: true)
        try Self.makeFakeApp(at: appURL, version: "1.1.0")

        let resolvedApp = appURL.standardizedFileURL.resolvingSymlinksInPath()
        #expect(
            MacUpdateInstaller.evaluateTarget(bundleURL: appURL, currentUID: getuid(), currentEUID: geteuid())
                == .eligible(targetAppURL: resolvedApp, requiresAdmin: false)
        )
        #expect(
            MacUpdateInstaller.evaluateTarget(bundleURL: appURL, currentUID: getuid() &+ 1, currentEUID: 501)
                == .eligible(targetAppURL: resolvedApp, requiresAdmin: true)
        )

        // Read-only parent directory forces admin requirement (unless running as root).
        if geteuid() != 0 {
            try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o555)], ofItemAtPath: appDir.path)
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: appDir.path)
            }
            #expect(
                MacUpdateInstaller.evaluateTarget(bundleURL: appURL)
                    == .eligible(targetAppURL: resolvedApp, requiresAdmin: true)
            )
        }

        // App Translocation path is rejected even if writable.
        let translocated = root.appendingPathComponent("AppTranslocation/UUID/d/Pomelo.app", isDirectory: true)
        try Self.makeFakeApp(at: translocated)
        #expect(MacUpdateInstaller.evaluateTarget(bundleURL: translocated) == .ineligible(.appTranslocated))
    }

    @Test("Parses hdiutil attach plist output")
    func parseHdiutilPlist() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>system-entities</key>
            <array>
                <dict>
                    <key>content-hint</key>
                    <string>GUID_partition_scheme</string>
                    <key>dev-entry</key>
                    <string>/dev/disk9</string>
                </dict>
                <dict>
                    <key>content-hint</key>
                    <string>Apple_HFS</string>
                    <key>dev-entry</key>
                    <string>/dev/disk9s1</string>
                    <key>mount-point</key>
                    <string>/Volumes/Pomelo</string>
                </dict>
            </array>
        </dict>
        </plist>
        """
        let parsed = MacUpdateInstaller.parseHdiutilAttachPlist(Data(xml.utf8))
        #expect(parsed?.deviceNode == "/dev/disk9")
        #expect(parsed?.mountPoint == "/Volumes/Pomelo")
        #expect(MacUpdateInstaller.parseHdiutilAttachPlist(Data("<plist></plist>".utf8)) == nil)
    }

    @Test("Locates app bundles safely and skips symlinks or ambiguous folders")
    func locateAppBundles() throws {
        let root = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default

        // Wrapper directory + __MACOSX
        let wrapperCase = root.appendingPathComponent("wrapped", isDirectory: true)
        try fm.createDirectory(at: wrapperCase.appendingPathComponent("__MACOSX"), withIntermediateDirectories: true)
        let nestedApp = wrapperCase.appendingPathComponent("release/Pomelo.app", isDirectory: true)
        try Self.makeFakeApp(at: nestedApp)
        #expect(
            MacUpdateInstaller.locateAppBundle(in: wrapperCase, preferredName: "Pomelo.app")?.resolvingSymlinksInPath().path
                == nestedApp.resolvingSymlinksInPath().path
        )

        // Symlinked .app is ignored
        let symlinkCase = root.appendingPathComponent("symlink", isDirectory: true)
        try fm.createDirectory(at: symlinkCase, withIntermediateDirectories: true)
        try fm.createSymbolicLink(
            at: symlinkCase.appendingPathComponent("Pomelo.app"),
            withDestinationURL: nestedApp
        )
        #expect(MacUpdateInstaller.locateAppBundle(in: symlinkCase, preferredName: "Pomelo.app") == nil)

        // Two unrelated .app bundles are ambiguous
        let ambiguous = root.appendingPathComponent("ambiguous", isDirectory: true)
        try Self.makeFakeApp(at: ambiguous.appendingPathComponent("Alpha.app"))
        try Self.makeFakeApp(at: ambiguous.appendingPathComponent("Beta.app"))
        #expect(MacUpdateInstaller.locateAppBundle(in: ambiguous, preferredName: "Pomelo.app") == nil)
        #expect(MacUpdateInstaller.locateAppBundle(in: ambiguous, preferredName: "Beta.app")?.lastPathComponent == "Beta.app")
    }

    @Test("Prepares and validates signed ZIP and DMG updates and rejects invalid bundles")
    func prepareAndValidateZipAndDmg() async throws {
        let root = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let targetApp = root.appendingPathComponent("Pomelo.app", isDirectory: true)
        try Self.makeFakeApp(at: targetApp, version: "1.1.0", marker: "old")

        let updatesDir = root.appendingPathComponent("updates", isDirectory: true)
        let srcDir = root.appendingPathComponent("src", isDirectory: true)
        let newApp = srcDir.appendingPathComponent("Pomelo.app", isDirectory: true)
        try Self.makeFakeApp(at: newApp, version: "1.2.0", marker: "new", sign: true)

        // ZIP package
        let zipURL = root.appendingPathComponent("Pomelo-v1.2.0-macos-arm64.zip", isDirectory: false)
        let (zipCode, _, zipErr) = try Self.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", newApp.path, zipURL.path])
        #expect(zipCode == 0, "zip failed: \(zipErr)")

        let stagedZip = try await MacUpdateInstaller.prepareUpdate(
            installerURL: zipURL,
            updatesDirectory: updatesDir,
            expectedVersion: "1.2.0",
            targetBundleURL: targetApp,
            expectedBundleIdentifier: "com.pomelo.macos",
            verifyCodeSignature: true
        )
        #expect(stagedZip.version == "1.2.0")
        let stagedPerms = (try FileManager.default.attributesOfItem(atPath: stagedZip.stagingDirectory.path)[.posixPermissions] as? NSNumber)?.intValue
        #expect(stagedPerms == 0o700)
        stagedZip.cleanupStaging()

        // DMG package (and verify volume is detached afterwards)
        let dmgURL = root.appendingPathComponent("Pomelo-v1.2.0-macos-universal.dmg", isDirectory: false)
        let volName = "PomeloTest-\(UUID().uuidString.prefix(8))"
        let (dmgCode, _, dmgErr) = try Self.run("/usr/bin/hdiutil", [
            "create", "-volname", volName, "-srcfolder", srcDir.path, "-format", "UDRO", "-ov", dmgURL.path,
        ])
        #expect(dmgCode == 0, "dmg create failed: \(dmgErr)")

        let stagedDmg = try await MacUpdateInstaller.prepareUpdate(
            installerURL: dmgURL,
            updatesDirectory: updatesDir,
            expectedVersion: "v1.2.0",
            targetBundleURL: targetApp,
            expectedBundleIdentifier: "com.pomelo.macos",
            verifyCodeSignature: true
        )
        #expect(stagedDmg.version == "1.2.0")
        #expect(!FileManager.default.fileExists(atPath: "/Volumes/\(volName)"))
        stagedDmg.cleanupStaging()

        // Mounted read-only DMG target is reported ineligible
        let (attachCode, attachOut, attachErr) = try Self.run("/usr/bin/hdiutil", [
            "attach", "-nobrowse", "-readonly", "-noverify", "-noautoopen", "-plist", dmgURL.path,
        ])
        #expect(attachCode == 0, "attach failed: \(attachErr)")
        if let mounted = MacUpdateInstaller.parseHdiutilAttachPlist(Data(attachOut.utf8)) {
            defer {
                _ = try? Self.run("/usr/bin/hdiutil", ["detach", mounted.deviceNode ?? mounted.mountPoint, "-force", "-quiet"])
            }
            let mountedApp = URL(fileURLWithPath: mounted.mountPoint, isDirectory: true)
                .appendingPathComponent("Pomelo.app", isDirectory: true)
            #expect(MacUpdateInstaller.evaluateTarget(bundleURL: mountedApp) == .ineligible(.readOnlyVolume))
        }

        // Bundle ID mismatch
        await #expect(throws: MacUpdateInstallError.self) {
            _ = try await MacUpdateInstaller.prepareUpdate(
                installerURL: zipURL,
                updatesDirectory: updatesDir,
                expectedVersion: "1.2.0",
                targetBundleURL: targetApp,
                expectedBundleIdentifier: "com.other.app",
                verifyCodeSignature: true
            )
        }

        // Version mismatch
        await #expect(throws: MacUpdateInstallError.self) {
            _ = try await MacUpdateInstaller.prepareUpdate(
                installerURL: zipURL,
                updatesDirectory: updatesDir,
                expectedVersion: "1.3.0",
                targetBundleURL: targetApp,
                expectedBundleIdentifier: "com.pomelo.macos",
                verifyCodeSignature: true
            )
        }

        // Tampered code signature
        try "tampered".write(
            to: newApp.appendingPathComponent("Contents/Resources/marker.txt"),
            atomically: true,
            encoding: .utf8
        )
        let tamperedZip = root.appendingPathComponent("tampered.zip", isDirectory: false)
        _ = try Self.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", newApp.path, tamperedZip.path])
        await #expect(throws: MacUpdateInstallError.self) {
            _ = try await MacUpdateInstaller.prepareUpdate(
                installerURL: tamperedZip,
                updatesDirectory: updatesDir,
                expectedVersion: "1.2.0",
                targetBundleURL: targetApp,
                expectedBundleIdentifier: "com.pomelo.macos",
                verifyCodeSignature: true
            )
        }

        // Incompatible LSMinimumSystemVersion
        let futureApp = root.appendingPathComponent("future/Pomelo.app", isDirectory: true)
        try Self.makeFakeApp(at: futureApp, version: "1.2.0", minSystemVersion: "99.0")
        let futureZip = root.appendingPathComponent("future.zip", isDirectory: false)
        _ = try Self.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", futureApp.path, futureZip.path])
        await #expect(throws: MacUpdateInstallError.self) {
            _ = try await MacUpdateInstaller.prepareUpdate(
                installerURL: futureZip,
                updatesDirectory: updatesDir,
                expectedVersion: "1.2.0",
                targetBundleURL: targetApp,
                expectedBundleIdentifier: "com.pomelo.macos",
                verifyCodeSignature: false
            )
        }

        // No leftover staging directories after failed prepares
        let remaining = (try? FileManager.default.contentsOfDirectory(atPath: updatesDir.path)) ?? []
        #expect(remaining.filter { $0.hasPrefix(MacUpdateInstaller.stagingPrefix) }.isEmpty)
    }

    @Test("Swap script passes sh -n with special path characters and atomically swaps after PID exits")
    func swapScriptEndToEnd() throws {
        let root = try Self.makeTempDir(prefix: "pomelo ota's test")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default

        let updatesDir = root.appendingPathComponent("updates", isDirectory: true)
        let stagingDir = updatesDir.appendingPathComponent("staging-1", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        let targetApp = root.appendingPathComponent("Pomelo.app", isDirectory: true)
        let stagedApp = stagingDir.appendingPathComponent("Pomelo.app", isDirectory: true)
        let installerFile = updatesDir.appendingPathComponent("Pomelo-v1.2.0.dmg", isDirectory: false)
        let statusFile = updatesDir.appendingPathComponent(MacUpdateInstaller.statusFileName, isDirectory: false)
        let logFile = stagingDir.appendingPathComponent("update.log", isDirectory: false)
        let relaunchMarker = root.appendingPathComponent("relaunched.txt", isDirectory: false)

        try Self.makeFakeApp(at: targetApp, version: "1.1.0", marker: "old-build")
        try Self.makeFakeApp(at: stagedApp, version: "1.2.0", marker: "new-build")
        try Data("dmg".utf8).write(to: installerFile)

        let staged = StagedMacUpdate(
            version: "1.2.0",
            bundleIdentifier: "com.pomelo.macos",
            stagingDirectory: stagingDir,
            stagedAppURL: stagedApp,
            installerURL: installerFile,
            targetAppURL: targetApp,
            requiresAdmin: false,
            syncTunHelper: false,
            expectedCoreSHA256: nil
        )

        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["0.25"]
        try sleeper.run()

        let markerQ = TunPermissionService.shellSingleQuoted(relaunchMarker.path)
        let swapScript = MacUpdateInstaller.buildSwapScript(
            staged: staged,
            statusFileURL: statusFile,
            logFileURL: logFile,
            parentPID: sleeper.processIdentifier,
            launchUID: getuid(),
            launchGID: getgid(),
            tunHelperPath: root.appendingPathComponent("tun-helper").path,
            waitTimeoutSeconds: 5,
            relaunchCommandOverride: "  printf 'ok' > \(markerQ)"
        )
        let swapURL = stagingDir.appendingPathComponent("swap.sh", isDirectory: false)
        try swapScript.write(to: swapURL, atomically: true, encoding: .utf8)

        let runnerScript = MacUpdateInstaller.buildUserRunnerScript(
            swapScriptURL: swapURL,
            targetAppURL: targetApp,
            statusFileURL: statusFile,
            version: "1.2.0",
            adminPrompt: "Prompt with 'quote' and \"double\"",
            parentPID: sleeper.processIdentifier,
            waitTimeoutSeconds: 5
        )
        let runnerURL = stagingDir.appendingPathComponent("runner.sh", isDirectory: false)
        try runnerScript.write(to: runnerURL, atomically: true, encoding: .utf8)

        let (synSwap, _, synSwapErr) = try Self.run("/bin/sh", ["-n", swapURL.path])
        #expect(synSwap == 0, "swap.sh syntax error: \(synSwapErr)")
        let (synRunner, _, synRunnerErr) = try Self.run("/bin/sh", ["-n", runnerURL.path])
        #expect(synRunner == 0, "runner.sh syntax error: \(synRunnerErr)")

        let (code, _, err) = try Self.run("/bin/sh", [swapURL.path, "--wait", "--relaunch"])
        sleeper.waitUntilExit()
        #expect(code == 0, "swap.sh failed: \(err)")
        #expect(!sleeper.isRunning)

        let installedMarker = try String(contentsOf: targetApp.appendingPathComponent("Contents/Resources/marker.txt"), encoding: .utf8)
        #expect(installedMarker == "new-build")
        #expect(!fm.fileExists(atPath: installerFile.path))
        #expect(!fm.fileExists(atPath: stagedApp.path))
        #expect(fm.fileExists(atPath: relaunchMarker.path))

        let pending = MacUpdateInstaller.consumePendingResult(updatesDirectory: updatesDir, currentVersion: "1.2.0")
        #expect(pending == .succeeded(version: "1.2.0"))
        #expect(!fm.fileExists(atPath: stagingDir.path))
    }

    @Test("Swap script aborts cleanly on wait timeout and reports permission errors accurately")
    func swapScriptFailurePaths() throws {
        let root = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default

        let appsDir = root.appendingPathComponent("Apps", isDirectory: true)
        let updatesDir = root.appendingPathComponent("updates", isDirectory: true)
        let stagingDir = updatesDir.appendingPathComponent("staging-fail", isDirectory: true)
        try fm.createDirectory(at: appsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        let targetApp = appsDir.appendingPathComponent("Pomelo.app", isDirectory: true)
        let stagedApp = stagingDir.appendingPathComponent("Pomelo.app", isDirectory: true)
        let installerFile = updatesDir.appendingPathComponent("Pomelo-v1.2.0.dmg", isDirectory: false)
        let statusFile = updatesDir.appendingPathComponent(MacUpdateInstaller.statusFileName, isDirectory: false)
        let logFile = stagingDir.appendingPathComponent("update.log", isDirectory: false)

        try Self.makeFakeApp(at: targetApp, version: "1.1.0", marker: "old-intact")
        try Self.makeFakeApp(at: stagedApp, version: "1.2.0", marker: "new-build")
        try Data("dmg".utf8).write(to: installerFile)

        let staged = StagedMacUpdate(
            version: "1.2.0",
            bundleIdentifier: "com.pomelo.macos",
            stagingDirectory: stagingDir,
            stagedAppURL: stagedApp,
            installerURL: installerFile,
            targetAppURL: targetApp,
            requiresAdmin: false,
            syncTunHelper: false,
            expectedCoreSHA256: nil
        )

        // Timeout waiting for current test process PID (which stays alive)
        let timeoutScript = MacUpdateInstaller.buildSwapScript(
            staged: staged,
            statusFileURL: statusFile,
            logFileURL: logFile,
            parentPID: getpid(),
            launchUID: getuid(),
            launchGID: getgid(),
            tunHelperPath: root.appendingPathComponent("tun-helper").path,
            waitTimeoutSeconds: 1,
            relaunchCommandOverride: "  true"
        )
        let swapURL = stagingDir.appendingPathComponent("swap.sh", isDirectory: false)
        try timeoutScript.write(to: swapURL, atomically: true, encoding: .utf8)

        let (timeoutCode, _, _) = try Self.run("/bin/sh", [swapURL.path, "--wait"])
        #expect(timeoutCode != 0)
        #expect(
            (try String(contentsOf: targetApp.appendingPathComponent("Contents/Resources/marker.txt"), encoding: .utf8))
                == "old-intact"
        )
        #expect(fm.fileExists(atPath: installerFile.path))

        // Permission error: returns needAdminExitCode without --relaunch, and writes failed status with --relaunch.
        if geteuid() != 0 {
            try? fm.removeItem(at: statusFile)
            let relaunchMarker = root.appendingPathComponent("relaunch-on-fail.txt", isDirectory: false)
            let markerQ = TunPermissionService.shellSingleQuoted(relaunchMarker.path)
            let permScript = MacUpdateInstaller.buildSwapScript(
                staged: staged,
                statusFileURL: statusFile,
                logFileURL: logFile,
                parentPID: 0,
                launchUID: getuid(),
                launchGID: getgid(),
                tunHelperPath: root.appendingPathComponent("tun-helper").path,
                waitTimeoutSeconds: 1,
                relaunchCommandOverride: "  printf 'old' > \(markerQ)"
            )
            try permScript.write(to: swapURL, atomically: true, encoding: .utf8)

            try fm.setAttributes([.posixPermissions: NSNumber(value: 0o555)], ofItemAtPath: appsDir.path)
            defer {
                try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: appsDir.path)
            }

            let (escCode, _, _) = try Self.run("/bin/sh", [swapURL.path])
            #expect(escCode == MacUpdateInstaller.needAdminExitCode)

            let (directFailCode, _, _) = try Self.run("/bin/sh", [swapURL.path, "--relaunch"])
            #expect(directFailCode == 1)
            #expect(fm.fileExists(atPath: relaunchMarker.path))
            let result = MacUpdateInstaller.consumePendingResult(updatesDirectory: updatesDir, currentVersion: "1.1.0")
            if case .failed = result {} else {
                Issue.record("Expected failed result, got \(String(describing: result))")
            }
        }
    }

    @Test("Consumes pending update results and detects version mismatch on restart")
    func consumePendingResults() throws {
        let root = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        let statusURL = root.appendingPathComponent(MacUpdateInstaller.statusFileName, isDirectory: false)

        try "succeeded\n1.2.0\n".write(to: statusURL, atomically: true, encoding: .utf8)
        let mismatch = MacUpdateInstaller.consumePendingResult(updatesDirectory: root, currentVersion: "1.1.0")
        if case .failed(let version, _) = mismatch {
            #expect(version == "1.2.0")
        } else {
            Issue.record("Expected mismatch failure, got \(String(describing: mismatch))")
        }

        try "succeeded_tun_warning\n1.2.0\n".write(to: statusURL, atomically: true, encoding: .utf8)
        let tunWarn = MacUpdateInstaller.consumePendingResult(updatesDirectory: root, currentVersion: "1.2.0")
        #expect(tunWarn == .succeededWithTunWarning(version: "1.2.0"))

        let freshStaging = root.appendingPathComponent("staging-fresh", isDirectory: true)
        try fm.createDirectory(at: freshStaging, withIntermediateDirectories: true)
        try "failed\n1.2.0\nDisk full\n".write(to: statusURL, atomically: true, encoding: .utf8)
        let failed = MacUpdateInstaller.consumePendingResult(updatesDirectory: root, currentVersion: "1.1.0")
        #expect(failed == .failed(version: "1.2.0", message: "Disk full"))
        #expect(fm.fileExists(atPath: freshStaging.path))
    }

    @Test("Detached launch command avoids nohup, verifies PID handshake, and returns without waiting")
    func detachedLaunchHandshake() throws {
        let root = try Self.makeTempDir(prefix: "pomelo detach's test")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default

        let scriptURL = root.appendingPathComponent("worker.sh", isDirectory: false)
        let logURL = root.appendingPathComponent("update.log", isDirectory: false)
        let pidURL = root.appendingPathComponent("helper.pid", isDirectory: false)
        let doneURL = root.appendingPathComponent("done.txt", isDirectory: false)

        let worker = """
        #!/bin/sh
        trap '' HUP
        printf '%s\\n' "$$" > \(TunPermissionService.shellSingleQuoted(pidURL.path))
        /bin/sleep 0.8
        printf 'done' > \(TunPermissionService.shellSingleQuoted(doneURL.path))
        """
        try worker.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: scriptURL.path)

        let cmd = MacUpdateInstaller.buildDetachedLaunchCommand(
            scriptURL: scriptURL,
            arguments: ["--wait", "--relaunch"],
            logFileURL: logURL,
            pidFileURL: pidURL
        )
        #expect(!cmd.contains("nohup"))

        let start = ContinuousClock.now
        let (code, _, err) = try Self.run("/bin/sh", ["-c", cmd])
        let elapsed = ContinuousClock.now - start
        #expect(code == 0, "detached launch failed: \(err)")
        #expect(elapsed < .milliseconds(700))
        #expect(fm.fileExists(atPath: pidURL.path))
        #expect(!fm.fileExists(atPath: doneURL.path))

        // Wait for detached worker to finish independently
        let deadline = Date().addingTimeInterval(3.0)
        while !fm.fileExists(atPath: doneURL.path) && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        #expect(fm.fileExists(atPath: doneURL.path))

        // A worker that exits without writing the PID file must report failure
        let failScriptURL = root.appendingPathComponent("fail.sh", isDirectory: false)
        let failPidURL = root.appendingPathComponent("fail.pid", isDirectory: false)
        let failLogURL = root.appendingPathComponent("fail.log", isDirectory: false)
        try "#!/bin/sh\necho boom >&2\nexit 1\n".write(to: failScriptURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: failScriptURL.path)
        let failCmd = MacUpdateInstaller.buildDetachedLaunchCommand(
            scriptURL: failScriptURL,
            arguments: [],
            logFileURL: failLogURL,
            pidFileURL: failPidURL
        )
        let (failCode, _, _) = try Self.run("/bin/sh", ["-c", failCmd])
        #expect(failCode != 0)
    }
}
