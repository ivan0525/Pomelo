import Foundation

public enum ThemePreference: String, Codable, CaseIterable, Sendable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }
}

public enum AppLocalePreference: String, Codable, CaseIterable, Sendable, Identifiable {
    case system
    case zh
    case en

    public var id: String { rawValue }

    public var isEnglish: Bool {
        switch self {
        case .en:
            return true
        case .zh:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "zh"
            return !preferred.lowercased().hasPrefix("zh")
        }
    }
}

public enum DnsEnhancedMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case fakeIp = "fake-ip"
    case redirHost = "redir-host"

    public var id: String { rawValue }

    public var apiValue: String { rawValue }
}

public enum AdBlockPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case balanced = "balanced"
    case strict = "strict"

    public var id: String { rawValue }

    public var relativePath: String {
        switch self {
        case .balanced:
            return "./rulesets/pomelo-adblock-balanced.mrs"
        case .strict:
            return "./rulesets/pomelo-adblock-strict.mrs"
        }
    }

    public var urls: [String] {
        switch self {
        case .balanced:
            return [
                "https://testingcf.jsdelivr.net/gh/TG-Twilight/AWAvenue-Ads-Rule@main/Filters/AWAvenue-Ads-Rule-Clash.mrs",
                "https://fastly.jsdelivr.net/gh/TG-Twilight/AWAvenue-Ads-Rule@main/Filters/AWAvenue-Ads-Rule-Clash.mrs",
                "https://raw.githubusercontent.com/TG-Twilight/AWAvenue-Ads-Rule/main/Filters/AWAvenue-Ads-Rule-Clash.mrs",
            ]
        case .strict:
            return [
                "https://testingcf.jsdelivr.net/gh/Cats-Team/AdRules@main/adrules-mihomo.mrs",
                "https://fastly.jsdelivr.net/gh/Cats-Team/AdRules@main/adrules-mihomo.mrs",
                "https://raw.githubusercontent.com/Cats-Team/AdRules/main/adrules-mihomo.mrs",
            ]
        }
    }

    public var primaryURL: String { urls[0] }

    public var mirrorURLs: [String] { Array(urls.dropFirst()) }
}

public enum AdBlockRejectAction: String, Codable, CaseIterable, Sendable {
    case reject = "reject"
    case rejectDrop = "reject-drop"
}

public struct AdBlockConfig: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var preset: AdBlockPreset
    public var allowlist: [String]
    public var rejectAction: AdBlockRejectAction

    public init(
        enabled: Bool = false,
        preset: AdBlockPreset = .balanced,
        allowlist: [String] = [],
        rejectAction: AdBlockRejectAction = .reject
    ) {
        self.enabled = enabled
        self.preset = preset
        self.allowlist = allowlist
        self.rejectAction = rejectAction
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, preset, allowlist, rejectAction
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let def = AdBlockConfig()
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? def.enabled
        self.preset = try c.decodeIfPresent(AdBlockPreset.self, forKey: .preset) ?? def.preset
        self.allowlist = try c.decodeIfPresent([String].self, forKey: .allowlist) ?? def.allowlist
        self.rejectAction = try c.decodeIfPresent(AdBlockRejectAction.self, forKey: .rejectAction) ?? def.rejectAction
    }

    public static func normalizeDomain(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return nil }

        for byte in s.utf8 {
            if byte == 0x20 || byte == 0x09 || byte == 0x0D || byte == 0x0A {
                return nil
            }
        }

        if s.hasPrefix("https://") {
            s.removeFirst("https://".count)
        } else if s.hasPrefix("http://") {
            s.removeFirst("http://".count)
        }

        if let cutIdx = s.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) {
            s = String(s[..<cutIdx])
        }

        if let colonIdx = s.firstIndex(of: ":") {
            let host = s[..<colonIdx]
            let port = s[s.index(after: colonIdx)...]
            guard !port.isEmpty, port.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else {
                return nil
            }
            s = String(host)
        }

        if s.hasPrefix("+.") {
            s.removeFirst(2)
        } else if s.hasPrefix("*.") {
            s.removeFirst(2)
        } else if s.hasPrefix(".") {
            s.removeFirst(1)
        }

        guard !s.isEmpty,
              s.contains("."),
              !s.hasPrefix("."),
              !s.hasSuffix("."),
              !s.contains("..") else {
            return nil
        }

        for byte in s.utf8 {
            let isLower = byte >= 0x61 && byte <= 0x7A
            let isDigit = byte >= 0x30 && byte <= 0x39
            if !isLower && !isDigit && byte != 0x2E && byte != 0x2D {
                return nil
            }
        }

        return s
    }

    public static func normalizeAllowlist(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        result.reserveCapacity(raw.count)
        for entry in raw {
            guard let domain = normalizeDomain(entry), seen.insert(domain).inserted else {
                continue
            }
            result.append(domain)
        }
        return result
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var theme: ThemePreference
    public var locale: AppLocalePreference
    public var mode: ProxyMode
    public var delayTestUrl: String
    public var systemProxyEnabled: Bool
    public var tunEnabled: Bool
    public var bypassLan: Bool
    public var bypassCn: Bool
    public var geoAutoUpdate: Bool
    public var closeConnectionsOnSwitch: Bool
    public var ipv6Enabled: Bool
    public var snifferEnabled: Bool
    public var unifiedDelay: Bool
    public var dnsEnhancedMode: DnsEnhancedMode
    public var mixedPort: Int
    public var launchAtLogin: Bool
    public var keepRunningInMenuBar: Bool
    public var adBlock: AdBlockConfig

    public init(
        theme: ThemePreference = .system,
        locale: AppLocalePreference = .system,
        mode: ProxyMode = .rule,
        delayTestUrl: String = "http://www.gstatic.com/generate_204",
        systemProxyEnabled: Bool = true,
        tunEnabled: Bool = false,
        bypassLan: Bool = true,
        bypassCn: Bool = true,
        geoAutoUpdate: Bool = true,
        closeConnectionsOnSwitch: Bool = true,
        ipv6Enabled: Bool = false,
        snifferEnabled: Bool = true,
        unifiedDelay: Bool = true,
        dnsEnhancedMode: DnsEnhancedMode = .fakeIp,
        mixedPort: Int = 7890,
        launchAtLogin: Bool = false,
        keepRunningInMenuBar: Bool = true,
        adBlock: AdBlockConfig = AdBlockConfig()
    ) {
        self.theme = theme
        self.locale = locale
        self.mode = mode
        self.delayTestUrl = delayTestUrl
        self.systemProxyEnabled = systemProxyEnabled
        self.tunEnabled = tunEnabled
        self.bypassLan = bypassLan
        self.bypassCn = bypassCn
        self.geoAutoUpdate = geoAutoUpdate
        self.closeConnectionsOnSwitch = closeConnectionsOnSwitch
        self.ipv6Enabled = ipv6Enabled
        self.snifferEnabled = snifferEnabled
        self.unifiedDelay = unifiedDelay
        self.dnsEnhancedMode = dnsEnhancedMode
        self.mixedPort = (1024...65535).contains(mixedPort) ? mixedPort : 7890
        self.launchAtLogin = launchAtLogin
        self.keepRunningInMenuBar = keepRunningInMenuBar
        self.adBlock = adBlock
    }

    private enum CodingKeys: String, CodingKey {
        case theme, locale, mode, delayTestUrl
        case systemProxyEnabled, tunEnabled, bypassLan, bypassCn
        case geoAutoUpdate, closeConnectionsOnSwitch, ipv6Enabled
        case snifferEnabled, unifiedDelay, dnsEnhancedMode
        case mixedPort, launchAtLogin, keepRunningInMenuBar
        case adBlock
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let def = AppSettings()
        self.theme = try c.decodeIfPresent(ThemePreference.self, forKey: .theme) ?? def.theme
        self.locale = try c.decodeIfPresent(AppLocalePreference.self, forKey: .locale) ?? def.locale
        self.mode = try c.decodeIfPresent(ProxyMode.self, forKey: .mode) ?? def.mode
        self.delayTestUrl = try c.decodeIfPresent(String.self, forKey: .delayTestUrl) ?? def.delayTestUrl
        self.systemProxyEnabled = try c.decodeIfPresent(Bool.self, forKey: .systemProxyEnabled) ?? def.systemProxyEnabled
        self.tunEnabled = try c.decodeIfPresent(Bool.self, forKey: .tunEnabled) ?? def.tunEnabled
        self.bypassLan = try c.decodeIfPresent(Bool.self, forKey: .bypassLan) ?? def.bypassLan
        self.bypassCn = try c.decodeIfPresent(Bool.self, forKey: .bypassCn) ?? def.bypassCn
        self.geoAutoUpdate = try c.decodeIfPresent(Bool.self, forKey: .geoAutoUpdate) ?? def.geoAutoUpdate
        self.closeConnectionsOnSwitch = try c.decodeIfPresent(Bool.self, forKey: .closeConnectionsOnSwitch) ?? def.closeConnectionsOnSwitch
        self.ipv6Enabled = try c.decodeIfPresent(Bool.self, forKey: .ipv6Enabled) ?? def.ipv6Enabled
        self.snifferEnabled = try c.decodeIfPresent(Bool.self, forKey: .snifferEnabled) ?? def.snifferEnabled
        self.unifiedDelay = try c.decodeIfPresent(Bool.self, forKey: .unifiedDelay) ?? def.unifiedDelay
        self.dnsEnhancedMode = try c.decodeIfPresent(DnsEnhancedMode.self, forKey: .dnsEnhancedMode) ?? def.dnsEnhancedMode
        let decodedPort = try c.decodeIfPresent(Int.self, forKey: .mixedPort) ?? def.mixedPort
        self.mixedPort = (1024...65535).contains(decodedPort) ? decodedPort : 7890
        self.launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? def.launchAtLogin
        self.keepRunningInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .keepRunningInMenuBar) ?? def.keepRunningInMenuBar
        self.adBlock = try c.decodeIfPresent(AdBlockConfig.self, forKey: .adBlock) ?? def.adBlock
    }
}
