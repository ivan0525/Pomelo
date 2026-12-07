import Foundation

public final class PomeloStorage: @unchecked Sendable {
    public let baseDirectory: URL
    public let profilesDirectory: URL
    public let coreHomeDirectory: URL
    public let tunCoreHomeDirectory: URL
    public let settingsFileURL: URL
    public let profilesIndexURL: URL
    public let activeProfileIdURL: URL
    public let runtimeYamlURL: URL

    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let resolvedBase: URL
        if let baseDirectory {
            resolvedBase = baseDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            resolvedBase = appSupport.appendingPathComponent("Pomelo", isDirectory: true)
        }
        self.baseDirectory = resolvedBase
        self.profilesDirectory = resolvedBase.appendingPathComponent("profiles", isDirectory: true)
        self.coreHomeDirectory = resolvedBase.appendingPathComponent("core", isDirectory: true)
        self.tunCoreHomeDirectory = resolvedBase.appendingPathComponent("core-tun", isDirectory: true)
        self.settingsFileURL = resolvedBase.appendingPathComponent("settings.json", isDirectory: false)
        self.profilesIndexURL = resolvedBase.appendingPathComponent("profiles.json", isDirectory: false)
        self.activeProfileIdURL = resolvedBase.appendingPathComponent("active_profile.txt", isDirectory: false)
        self.runtimeYamlURL = resolvedBase.appendingPathComponent("core/runtime.yaml", isDirectory: false)

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .millisecondsSince1970
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .millisecondsSince1970
        self.decoder = dec
    }

    public func ensureDirectories() throws {
        try fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: profilesDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: coreHomeDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: tunCoreHomeDirectory, withIntermediateDirectories: true)
    }

    public func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsFileURL),
              let decoded = try? decoder.decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    public func saveSettings(_ settings: AppSettings) throws {
        try ensureDirectories()
        let data = try encoder.encode(settings)
        try data.write(to: settingsFileURL, options: .atomic)
    }

    public func loadProfiles() -> [Profile] {
        guard let data = try? Data(contentsOf: profilesIndexURL),
              let decoded = try? decoder.decode([Profile].self, from: data) else {
            return []
        }
        return decoded
    }

    public func saveProfiles(_ profiles: [Profile]) throws {
        try ensureDirectories()
        let data = try encoder.encode(profiles)
        try data.write(to: profilesIndexURL, options: .atomic)
    }

    public func loadActiveProfileId() -> String? {
        guard let raw = try? String(contentsOf: activeProfileIdURL, encoding: .utf8) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func saveActiveProfileId(_ id: String?) throws {
        try ensureDirectories()
        if let id, !id.isEmpty {
            try id.write(to: activeProfileIdURL, atomically: true, encoding: .utf8)
        } else if fileManager.fileExists(atPath: activeProfileIdURL.path) {
            try fileManager.removeItem(at: activeProfileIdURL)
        }
    }

    public func profileFileURL(id: String) -> URL {
        profilesDirectory.appendingPathComponent("\(id).yaml", isDirectory: false)
    }

    @discardableResult
    public func writeProfileFile(id: String, content: String) throws -> URL {
        try ensureDirectories()
        let url = profileFileURL(id: id)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    public func readProfileContent(_ profile: Profile) -> String? {
        try? String(contentsOfFile: profile.filePath, encoding: .utf8)
    }

    public func deleteProfileFile(_ profile: Profile) {
        try? fileManager.removeItem(atPath: profile.filePath)
    }

    /// Copies bundled offline GeoIP/GeoSite databases into coreHomeDirectory if missing.
    public func seedGeoDatabasesIfNeeded(resourceSearchRoots: [URL] = []) {
        try? ensureDirectories()
        var roots = resourceSearchRoots
        if let bundleRes = Bundle.main.resourceURL {
            roots.append(bundleRes)
            roots.append(bundleRes.appendingPathComponent("geo", isDirectory: true))
        }
        let cwd = URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)
        roots.append(cwd.appendingPathComponent("assets/geo", isDirectory: true))
        roots.append(cwd.appendingPathComponent("../assets/geo", isDirectory: true))

        let dbFiles: [(source: String, destination: String)] = [
            ("geoip.metadb", "geoip.metadb"),
            ("geosite.dat", "GeoSite.dat"),
        ]

        for entry in dbFiles {
            let dst = coreHomeDirectory.appendingPathComponent(entry.destination, isDirectory: false)
            if fileManager.fileExists(atPath: dst.path) {
                continue
            }
            for root in roots {
                let candidate = root.appendingPathComponent(entry.source, isDirectory: false)
                if fileManager.fileExists(atPath: candidate.path) {
                    try? fileManager.copyItem(at: candidate, to: dst)
                    break
                }
            }
        }

        // Mirror Geo databases into isolated TUN home via symlinks so root-owned
        // cache files from TUN runs never affect standard user-mode core runs.
        for entry in dbFiles {
            let src = coreHomeDirectory.appendingPathComponent(entry.destination, isDirectory: false)
            let tunDst = tunCoreHomeDirectory.appendingPathComponent(entry.destination, isDirectory: false)
            if fileManager.fileExists(atPath: src.path), !fileManager.fileExists(atPath: tunDst.path) {
                try? fileManager.createSymbolicLink(at: tunDst, withDestinationURL: src)
            }
        }
    }
}
