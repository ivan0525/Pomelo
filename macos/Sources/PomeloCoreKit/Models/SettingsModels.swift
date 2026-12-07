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
        keepRunningInMenuBar: Bool = true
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
    }

    private enum CodingKeys: String, CodingKey {
        case theme, locale, mode, delayTestUrl
        case systemProxyEnabled, tunEnabled, bypassLan, bypassCn
        case geoAutoUpdate, closeConnectionsOnSwitch, ipv6Enabled
        case snifferEnabled, unifiedDelay, dnsEnhancedMode
        case mixedPort, launchAtLogin, keepRunningInMenuBar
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
    }
}
