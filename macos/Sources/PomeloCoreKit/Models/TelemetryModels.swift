import Foundation

public struct TrafficSample: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let timestamp: Date
    public let upBytesPerSec: Int64
    public let downBytesPerSec: Int64

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        upBytesPerSec: Int64 = 0,
        downBytesPerSec: Int64 = 0
    ) {
        self.id = id
        self.timestamp = timestamp
        self.upBytesPerSec = upBytesPerSec
        self.downBytesPerSec = downBytesPerSec
    }

    private enum CodingKeys: String, CodingKey {
        case up, down
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.timestamp = Date()
        self.upBytesPerSec = try c.decodeIfPresent(Int64.self, forKey: .up) ?? 0
        self.downBytesPerSec = try c.decodeIfPresent(Int64.self, forKey: .down) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(upBytesPerSec, forKey: .up)
        try c.encode(downBytesPerSec, forKey: .down)
    }
}

public struct ConnectionMetadata: Codable, Equatable, Sendable {
    public let network: String
    public let type: String
    public let sourceIP: String
    public let destinationIP: String
    public let sourcePort: String
    public let destinationPort: String
    public let host: String
    public let dnsMode: String?
    public let processPath: String?

    public init(
        network: String = "",
        type: String = "",
        sourceIP: String = "",
        destinationIP: String = "",
        sourcePort: String = "",
        destinationPort: String = "",
        host: String = "",
        dnsMode: String? = nil,
        processPath: String? = nil
    ) {
        self.network = network
        self.type = type
        self.sourceIP = sourceIP
        self.destinationIP = destinationIP
        self.sourcePort = sourcePort
        self.destinationPort = destinationPort
        self.host = host
        self.dnsMode = dnsMode
        self.processPath = processPath
    }

    public var displayTarget: String {
        let targetHost = host.isEmpty ? destinationIP : host
        return destinationPort.isEmpty ? targetHost : "\(targetHost):\(destinationPort)"
    }

    private enum CodingKeys: String, CodingKey {
        case network, type, sourceIP, destinationIP, sourcePort, destinationPort, host, dnsMode, processPath
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.network = try c.decodeIfPresent(String.self, forKey: .network) ?? ""
        self.type = try c.decodeIfPresent(String.self, forKey: .type) ?? ""
        self.sourceIP = try c.decodeIfPresent(String.self, forKey: .sourceIP) ?? ""
        self.destinationIP = try c.decodeIfPresent(String.self, forKey: .destinationIP) ?? ""
        if let s = try? c.decodeIfPresent(String.self, forKey: .sourcePort) {
            self.sourcePort = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .sourcePort) {
            self.sourcePort = String(n)
        } else {
            self.sourcePort = ""
        }
        if let s = try? c.decodeIfPresent(String.self, forKey: .destinationPort) {
            self.destinationPort = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .destinationPort) {
            self.destinationPort = String(n)
        } else {
            self.destinationPort = ""
        }
        self.host = try c.decodeIfPresent(String.self, forKey: .host) ?? ""
        self.dnsMode = try c.decodeIfPresent(String.self, forKey: .dnsMode)
        self.processPath = try c.decodeIfPresent(String.self, forKey: .processPath)
    }
}

public struct ConnectionItem: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let metadata: ConnectionMetadata
    public let upload: Int64
    public let download: Int64
    public let start: Date?
    public let chains: [String]
    public let rule: String
    public let rulePayload: String

    public init(
        id: String,
        metadata: ConnectionMetadata,
        upload: Int64 = 0,
        download: Int64 = 0,
        start: Date? = nil,
        chains: [String] = [],
        rule: String = "",
        rulePayload: String = ""
    ) {
        self.id = id
        self.metadata = metadata
        self.upload = upload
        self.download = download
        self.start = start
        self.chains = chains
        self.rule = rule
        self.rulePayload = rulePayload
    }

    public var totalBytes: Int64 { upload + download }

    public var displayRule: String {
        rulePayload.isEmpty ? rule : "\(rule),\(rulePayload)"
    }

    /// Mihomo reports chains innermost -> outermost; reverse to show Group -> Node.
    public var displayChain: String {
        chains.reversed().joined(separator: " → ")
    }

    private enum CodingKeys: String, CodingKey {
        case id, metadata, upload, download, start, chains, rule, rulePayload
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.metadata = try c.decodeIfPresent(ConnectionMetadata.self, forKey: .metadata) ?? ConnectionMetadata()
        self.upload = try c.decodeIfPresent(Int64.self, forKey: .upload) ?? 0
        self.download = try c.decodeIfPresent(Int64.self, forKey: .download) ?? 0
        self.chains = try c.decodeIfPresent([String].self, forKey: .chains) ?? []
        self.rule = try c.decodeIfPresent(String.self, forKey: .rule) ?? ""
        self.rulePayload = try c.decodeIfPresent(String.self, forKey: .rulePayload) ?? ""
        if let rawStart = try c.decodeIfPresent(String.self, forKey: .start) {
            self.start = PomeloDateParser.parseISO8601(rawStart)
        } else {
            self.start = nil
        }
    }
}

public struct ConnectionSnapshot: Codable, Equatable, Sendable {
    public let downloadTotal: Int64
    public let uploadTotal: Int64
    public let memory: Int64
    public let connections: [ConnectionItem]

    public init(
        downloadTotal: Int64 = 0,
        uploadTotal: Int64 = 0,
        memory: Int64 = 0,
        connections: [ConnectionItem] = []
    ) {
        self.downloadTotal = downloadTotal
        self.uploadTotal = uploadTotal
        self.memory = memory
        self.connections = connections
    }

    private enum CodingKeys: String, CodingKey {
        case downloadTotal, uploadTotal, memory, connections
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.downloadTotal = try c.decodeIfPresent(Int64.self, forKey: .downloadTotal) ?? 0
        self.uploadTotal = try c.decodeIfPresent(Int64.self, forKey: .uploadTotal) ?? 0
        self.memory = try c.decodeIfPresent(Int64.self, forKey: .memory) ?? 0
        self.connections = try c.decodeIfPresent([ConnectionItem].self, forKey: .connections) ?? []
    }
}

public enum MihomoLogLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case debug
    case info
    case warning
    case error
    case silent

    public var id: String { rawValue }
    public var apiValue: String { rawValue }
}

public struct LogEntry: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let type: String
    public let payload: String
    public let timestamp: Date

    public init(id: UUID = UUID(), type: String, payload: String, timestamp: Date = Date()) {
        self.id = id
        self.type = type
        self.payload = payload
        self.timestamp = timestamp
    }
}

public struct RuleProviderItem: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public let behavior: String
    public let vehicleType: String
    public let ruleCount: Int
    public let format: String?
    public let updatedAt: Date?

    public init(
        name: String,
        behavior: String,
        vehicleType: String,
        ruleCount: Int,
        format: String? = nil,
        updatedAt: Date? = nil
    ) {
        self.name = name
        self.behavior = behavior
        self.vehicleType = vehicleType
        self.ruleCount = ruleCount
        self.format = format
        self.updatedAt = updatedAt
    }
}

public struct RoutingRuleItem: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let type: String
    public let payload: String
    public let proxy: String

    public init(id: UUID = UUID(), type: String, payload: String, proxy: String) {
        self.id = id
        self.type = type
        self.payload = payload
        self.proxy = proxy
    }

    private enum CodingKeys: String, CodingKey {
        case type, payload, proxy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.type = try c.decodeIfPresent(String.self, forKey: .type) ?? ""
        self.payload = try c.decodeIfPresent(String.self, forKey: .payload) ?? ""
        self.proxy = try c.decodeIfPresent(String.self, forKey: .proxy) ?? ""
    }
}

public enum VpnStatus: String, Sendable, Equatable {
    case disconnected
    case connecting
    case connected
    case disconnecting
    case error
}

public struct VpnState: Sendable, Equatable {
    public let status: VpnStatus
    public let startedAt: Date?
    public let controllerAddress: String?
    public let controllerSecret: String?
    public let coreVersion: String?
    public let errorMessage: String?

    public init(
        status: VpnStatus = .disconnected,
        startedAt: Date? = nil,
        controllerAddress: String? = nil,
        controllerSecret: String? = nil,
        coreVersion: String? = nil,
        errorMessage: String? = nil
    ) {
        self.status = status
        self.startedAt = startedAt
        self.controllerAddress = controllerAddress
        self.controllerSecret = controllerSecret
        self.coreVersion = coreVersion
        self.errorMessage = errorMessage
    }

    public var isConnected: Bool { status == .connected }
    public var isConnecting: Bool { status == .connecting }
}

public struct CoreRuntimeOptions: Codable, Sendable, Equatable {
    public let controllerAddress: String
    public let controllerSecret: String
    public let mode: String
    public let ipv6Enabled: Bool
    public let unifiedDelay: Bool
    public let mixedPort: Int
    public let geoAutoUpdate: Bool
    public let desktopTunMode: Bool
    public let tunEnabled: Bool
    public let snifferEnabled: Bool
    public let dnsEnhancedMode: String
    public let bypassLan: Bool
    public let bypassCn: Bool
    public let lowMemoryMode: Bool
    public var adBlock: CoreAdBlockOptions?

    public init(
        controllerAddress: String,
        controllerSecret: String,
        settings: AppSettings,
        lowMemoryMode: Bool = false,
        adBlock: CoreAdBlockOptions? = nil
    ) {
        self.controllerAddress = controllerAddress
        self.controllerSecret = controllerSecret
        self.mode = settings.mode.apiValue
        self.ipv6Enabled = settings.ipv6Enabled
        self.unifiedDelay = settings.unifiedDelay
        self.mixedPort = settings.mixedPort
        self.geoAutoUpdate = settings.geoAutoUpdate
        self.desktopTunMode = true
        self.tunEnabled = settings.tunEnabled
        self.snifferEnabled = settings.snifferEnabled
        self.dnsEnhancedMode = settings.dnsEnhancedMode.apiValue
        self.bypassLan = settings.bypassLan
        self.bypassCn = settings.bypassCn
        self.lowMemoryMode = lowMemoryMode
        self.adBlock = adBlock ?? (settings.adBlock.enabled ? CoreAdBlockOptions(config: settings.adBlock) : nil)
    }
}
