import CryptoKit
import Darwin
import Foundation
import os

public enum TunAuthorizationStatus: Equatable, Sendable {
    case runningAsRoot
    case authorized
    case needsUpdate
    case notAuthorized

    public var isReady: Bool {
        self == .authorized || self == .runningAsRoot
    }
}

public enum TunPrivilegeActionResult: Equatable, Sendable {
    case succeeded
    case cancelled
    case failed(String)
}

/// Manages one-time macOS administrator authorization (Touch ID / password prompt via
/// AppleScript `with administrator privileges`) for the privileged `pomelo-core` helper
/// used by TUN virtual NIC mode, plus safe revocation and SHA-256 tamper/version checks.
public enum TunPermissionService: Sendable {
    public static let helperDirectoryPath = "/Library/Application Support/Pomelo"
    public static let helperBinaryPath = "/Library/Application Support/Pomelo/pomelo-core"

    private struct FileFingerprint: Equatable, Sendable {
        let size: off_t
        let inode: UInt64
        let mtimeSec: Int
        let mtimeNsec: Int
        let ctimeSec: Int
        let ctimeNsec: Int
    }

    private struct CachedFileHash: Sendable {
        let fingerprint: FileFingerprint
        let sha256: String
    }

    private static let hashCache = OSAllocatedUnfairLock<[String: CachedFileHash]>(initialState: [:])

    public static func statusAsync(
        bundledCoreURL: URL?,
        helperPath: String = helperBinaryPath,
        currentEuid: uid_t = geteuid()
    ) async -> TunAuthorizationStatus {
        await Task.detached(priority: .utility) {
            status(bundledCoreURL: bundledCoreURL, helperPath: helperPath, currentEuid: currentEuid)
        }.value
    }

    public static func status(
        bundledCoreURL: URL?,
        helperPath: String = helperBinaryPath,
        currentEuid: uid_t = geteuid()
    ) -> TunAuthorizationStatus {
        if currentEuid == 0 {
            return .runningAsRoot
        }

        guard let attrs = try? FileManager.default.attributesOfItem(atPath: helperPath),
              (attrs[.type] as? FileAttributeType) == .typeRegular,
              let ownerId = (attrs[.ownerAccountID] as? NSNumber)?.uint32Value,
              let posixPerms = (attrs[.posixPermissions] as? NSNumber)?.uint16Value else {
            return .notAuthorized
        }
        let isRootOwned = ownerId == 0
        let hasSetUID = (posixPerms & 0o4000) != 0
        let isExec = (posixPerms & 0o100) != 0

        guard isRootOwned, hasSetUID, isExec else {
            return .notAuthorized
        }

        if let bundledCoreURL,
           FileManager.default.isExecutableFile(atPath: bundledCoreURL.path) {
            guard let helperFP = fileFingerprint(path: helperPath),
                  let bundleFP = fileFingerprint(path: bundledCoreURL.path) else {
                return .needsUpdate
            }
            if helperFP.size != bundleFP.size {
                return .needsUpdate
            }
            guard let helperHash = cachedSha256Hex(filePath: helperPath, fingerprint: helperFP),
                  let bundleHash = cachedSha256Hex(filePath: bundledCoreURL.path, fingerprint: bundleFP) else {
                return .needsUpdate
            }
            return helperHash == bundleHash ? .authorized : .needsUpdate
        }

        return .authorized
    }

    public static func grantAuthorization(
        bundledCoreURL: URL,
        isEn: Bool
    ) async -> TunPrivilegeActionResult {
        guard FileManager.default.isExecutableFile(atPath: bundledCoreURL.path) else {
            let msg = isEn
                ? "Core binary not found inside Pomelo.app bundle."
                : "未在应用包内找到 pomelo-core 内核组件。"
            return .failed(msg)
        }

        let dirQ = shellSingleQuoted(helperDirectoryPath)
        let srcQ = shellSingleQuoted(bundledCoreURL.path)
        let dstQ = shellSingleQuoted(helperBinaryPath)

        let shellCmd = [
            "mkdir -p \(dirQ)",
            "cp -f \(srcQ) \(dstQ)",
            "(xattr -d com.apple.quarantine \(dstQ) 2>/dev/null || true)",
            "chown root:wheel \(dstQ)",
            "chmod 4755 \(dstQ)",
        ].joined(separator: " && ")

        let prompt = isEn
            ? "Pomelo needs administrator permission once to configure the TUN virtual network interface."
            : "Pomelo 需要一次系统授权以安装并启用 TUN 虚拟网卡服务组件。"

        let appleScript = """
        do shell script "\(appleScriptStringEscaped(shellCmd))" with administrator privileges with prompt "\(appleScriptStringEscaped(prompt))"
        """

        let res = await runOsascript(appleScript)
        if res.exitCode != 0 {
            if isUserCancelled(stderr: res.stderr) {
                return .cancelled
            }
            let detail = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return .failed(detail.isEmpty ? (isEn ? "Authorization failed." : "系统授权失败。") : detail)
        }

        let currentStatus = status(bundledCoreURL: bundledCoreURL)
        if currentStatus.isReady {
            return .succeeded
        }
        return .failed(
            isEn
                ? "Authorization completed, but helper verification failed."
                : "授权执行完成，但服务组件校验未通过，请重试。"
        )
    }

    public static func revokeAuthorization(isEn: Bool) async -> TunPrivilegeActionResult {
        guard FileManager.default.fileExists(atPath: helperBinaryPath) else {
            return .succeeded
        }

        let dirQ = shellSingleQuoted(helperDirectoryPath)
        let dstQ = shellSingleQuoted(helperBinaryPath)
        let shellCmd = "rm -f \(dstQ) && rmdir \(dirQ) 2>/dev/null || true"
        let prompt = isEn
            ? "Pomelo needs administrator permission to remove the TUN helper component."
            : "Pomelo 需要系统授权以移除已安装的 TUN 虚拟网卡服务组件。"

        let appleScript = """
        do shell script "\(appleScriptStringEscaped(shellCmd))" with administrator privileges with prompt "\(appleScriptStringEscaped(prompt))"
        """

        let res = await runOsascript(appleScript)
        if res.exitCode != 0 {
            if isUserCancelled(stderr: res.stderr) {
                return .cancelled
            }
            let detail = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return .failed(detail.isEmpty ? (isEn ? "Revoke failed." : "撤销授权失败。") : detail)
        }

        return .succeeded
    }

    public static func shellSingleQuoted(_ raw: String) -> String {
        "'" + raw.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func appleScriptStringEscaped(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func isUserCancelled(stderr: String) -> Bool {
        let lower = stderr.lowercased()
        return lower.contains("-128") || lower.contains("user canceled") || lower.contains("user cancelled")
    }

    private static func runOsascript(_ script: String) async -> (exitCode: Int32, stdout: String, stderr: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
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
                    continuation.resume(returning: (-1, "", error.localizedDescription))
                    return
                }

                if let data = script.data(using: .utf8) {
                    inPipe.fileHandleForWriting.write(data)
                }
                try? inPipe.fileHandleForWriting.close()

                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()

                let outStr = String(data: outData, encoding: .utf8) ?? ""
                let errStr = String(data: errData, encoding: .utf8) ?? ""
                continuation.resume(returning: (proc.terminationStatus, outStr, errStr))
            }
        }
    }

    internal static func sha256HexForTesting(filePath: String) -> String? {
        guard let fp = fileFingerprint(path: filePath) else { return nil }
        return cachedSha256Hex(filePath: filePath, fingerprint: fp)
    }

    private static func fileFingerprint(path: String) -> FileFingerprint? {
        let fd = Darwin.open(path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        var st = Darwin.stat()
        guard Darwin.fstat(fd, &st) == 0 else { return nil }
        return FileFingerprint(
            size: st.st_size,
            inode: st.st_ino,
            mtimeSec: st.st_mtimespec.tv_sec,
            mtimeNsec: st.st_mtimespec.tv_nsec,
            ctimeSec: st.st_ctimespec.tv_sec,
            ctimeNsec: st.st_ctimespec.tv_nsec
        )
    }

    private static func cachedSha256Hex(filePath: String, fingerprint: FileFingerprint) -> String? {
        if let hit = hashCache.withLock({ $0[filePath] }), hit.fingerprint == fingerprint {
            return hit.sha256
        }
        guard let digest = sha256Hex(filePath: filePath) else { return nil }
        hashCache.withLock { $0[filePath] = CachedFileHash(fingerprint: fingerprint, sha256: digest) }
        return digest
    }

    private static func sha256Hex(filePath: String) -> String? {
        guard let handle = FileHandle(forReadingAtPath: filePath) else {
            return nil
        }
        defer { try? handle.close() }

        var hasher = SHA256()
        let chunkSize = 1024 * 1024
        while true {
            let isDone: Bool
            let failed: Bool
            (isDone, failed) = autoreleasepool {
                do {
                    guard let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty else {
                        return (true, false)
                    }
                    hasher.update(data: chunk)
                    return (false, false)
                } catch {
                    return (true, true)
                }
            }
            if failed {
                return nil
            }
            if isDone {
                break
            }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
