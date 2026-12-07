import Foundation

public enum ProxyMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case rule
    case global
    case direct

    public var id: String { rawValue }

    public var apiValue: String { rawValue }

    public func label(isEn: Bool) -> String {
        switch self {
        case .rule: return isEn ? "Rule" : "规则"
        case .global: return isEn ? "Global" : "全局"
        case .direct: return isEn ? "Direct" : "直连"
        }
    }

    public var systemImage: String {
        switch self {
        case .rule: return "arrow.triangle.branch"
        case .global: return "globe"
        case .direct: return "arrow.right.circle"
        }
    }

    public static func fromApi(_ raw: String?) -> ProxyMode {
        guard let raw else { return .rule }
        return ProxyMode(rawValue: raw.lowercased()) ?? .rule
    }
}

public enum ProxyGroupType: String, Codable, Sendable {
    case selector = "Selector"
    case urlTest = "URLTest"
    case fallback = "Fallback"
    case loadBalance = "LoadBalance"
    case relay = "Relay"
    case unknown = "Unknown"

    public func localizedDescription(isEn: Bool) -> String {
        switch self {
        case .selector: return isEn ? "Manual Select" : "手动选择"
        case .urlTest: return isEn ? "Auto URL-Test" : "自动测速"
        case .fallback: return isEn ? "Fallback" : "故障转移"
        case .loadBalance: return isEn ? "Load Balance" : "负载均衡"
        case .relay: return isEn ? "Relay" : "链式代理"
        case .unknown: return isEn ? "Other" : "其他"
        }
    }

    public static func fromApi(_ raw: String?) -> ProxyGroupType {
        switch (raw ?? "").lowercased() {
        case "selector": return .selector
        case "urltest": return .urlTest
        case "fallback": return .fallback
        case "loadbalance": return .loadBalance
        case "relay": return .relay
        default: return .unknown
        }
    }

    public static func isGroupType(_ raw: String?) -> Bool {
        fromApi(raw) != .unknown
    }
}

public struct ProxyHistoryEntry: Codable, Equatable, Sendable {
    public let time: Date?
    public let delay: Int

    public init(time: Date? = nil, delay: Int) {
        self.time = time
        self.delay = delay
    }

    private enum CodingKeys: String, CodingKey {
        case time
        case delay
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.delay = try container.decodeIfPresent(Int.self, forKey: .delay) ?? 0
        if let rawTime = try container.decodeIfPresent(String.self, forKey: .time) {
            self.time = PomeloDateParser.parseISO8601(rawTime)
        } else {
            self.time = nil
        }
    }
}

public struct ProxyNode: Codable, Equatable, Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public let type: String
    public let udp: Bool
    public let server: String?
    public let port: Int?
    public var now: String?
    public let all: [String]
    public var history: [ProxyHistoryEntry]
    public let hidden: Bool
    public let icon: String?
    public var fixed: String?

    public init(
        name: String,
        type: String,
        udp: Bool = false,
        server: String? = nil,
        port: Int? = nil,
        now: String? = nil,
        all: [String] = [],
        history: [ProxyHistoryEntry] = [],
        hidden: Bool = false,
        icon: String? = nil,
        fixed: String? = nil
    ) {
        self.name = name
        self.type = type
        self.udp = udp
        self.server = server
        self.port = port
        self.now = now
        self.all = all
        self.history = history
        self.hidden = hidden
        self.icon = icon
        self.fixed = fixed
    }

    public var isGroup: Bool {
        ProxyGroupType.isGroupType(type) || !all.isEmpty
    }

    public var groupType: ProxyGroupType {
        ProxyGroupType.fromApi(type)
    }

    public var latestDelay: Int? {
        guard let last = history.last else { return nil }
        return last.delay > 0 ? last.delay : -1
    }

    public var shortProtocolTag: String {
        switch type.lowercased() {
        case "hysteria2", "hy2": return "HY2"
        case "hysteria": return "HY"
        case "vless": return "VLESS"
        case "vmess": return "VMESS"
        case "trojan": return "Trojan"
        case "shadowsocks", "ss": return "SS"
        case "shadowsocksr", "ssr": return "SSR"
        case "tuic": return "TUIC"
        case "wireguard", "wg": return "WG"
        case "urltest", "fallback": return "AUTO"
        case "selector": return "GROUP"
        case "direct": return "DIRECT"
        case "reject", "rejectdrop": return "REJECT"
        default: return type.uppercased()
        }
    }

    private enum CodingKeys: String, CodingKey {
        case name, type, udp, server, port, now, all, history, hidden, icon, fixed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.type = try c.decodeIfPresent(String.self, forKey: .type) ?? "Unknown"
        self.udp = try c.decodeIfPresent(Bool.self, forKey: .udp) ?? false
        self.server = try c.decodeIfPresent(String.self, forKey: .server)
        self.port = try c.decodeIfPresent(Int.self, forKey: .port)
        self.now = try c.decodeIfPresent(String.self, forKey: .now)
        self.all = try c.decodeIfPresent([String].self, forKey: .all) ?? []
        self.history = try c.decodeIfPresent([ProxyHistoryEntry].self, forKey: .history) ?? []
        self.hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        self.icon = try c.decodeIfPresent(String.self, forKey: .icon)
        self.fixed = try c.decodeIfPresent(String.self, forKey: .fixed)
    }
}

public struct ResolvedOutbound: Equatable, Sendable {
    public let primaryGroupName: String
    public let leafNodeName: String
    public let leafNode: ProxyNode?
    public let chain: [String]

    public init(primaryGroupName: String, leafNodeName: String, leafNode: ProxyNode?, chain: [String]) {
        self.primaryGroupName = primaryGroupName
        self.leafNodeName = leafNodeName
        self.leafNode = leafNode
        self.chain = chain
    }

    public static func resolve(
        proxies: [String: ProxyNode],
        groupOrder: [String],
        mode: ProxyMode
    ) -> ResolvedOutbound {
        if mode == .direct {
            return ResolvedOutbound(
                primaryGroupName: "DIRECT",
                leafNodeName: "DIRECT",
                leafNode: proxies["DIRECT"],
                chain: ["DIRECT"]
            )
        }

        if mode == .global, let global = proxies["GLOBAL"] {
            return traceChain(groupName: "GLOBAL", proxies: proxies)
                ?? ResolvedOutbound(
                    primaryGroupName: "GLOBAL",
                    leafNodeName: global.now ?? "DIRECT",
                    leafNode: proxies[global.now ?? "DIRECT"],
                    chain: ["GLOBAL", global.now ?? "DIRECT"]
                )
        }

        let candidates = groupOrder.filter { !$0.isEmpty && $0.uppercased() != "GLOBAL" }
        for name in candidates {
            if let resolved = traceChain(groupName: name, proxies: proxies) {
                return resolved
            }
        }
        return ResolvedOutbound(
            primaryGroupName: candidates.first ?? "Proxy",
            leafNodeName: "DIRECT",
            leafNode: proxies["DIRECT"],
            chain: ["DIRECT"]
        )
    }

    private static func traceChain(groupName: String, proxies: [String: ProxyNode]) -> ResolvedOutbound? {
        guard let root = proxies[groupName] else { return nil }
        var chain: [String] = [groupName]
        var visited: Set<String> = [groupName]
        var current = root
        while current.isGroup {
            guard let nextName = current.now, !nextName.isEmpty, !visited.contains(nextName) else {
                break
            }
            visited.insert(nextName)
            chain.append(nextName)
            guard let nextNode = proxies[nextName] else {
                return ResolvedOutbound(
                    primaryGroupName: groupName,
                    leafNodeName: nextName,
                    leafNode: nil,
                    chain: chain
                )
            }
            current = nextNode
        }
        let leaf = chain.last ?? groupName
        return ResolvedOutbound(
            primaryGroupName: groupName,
            leafNodeName: leaf,
            leafNode: proxies[leaf],
            chain: chain
        )
    }
}

public struct ParsedProxiesPreview: Codable, Equatable, Sendable {
    public let valid: Bool
    public let error: String?
    public let convertedYaml: String?
    public let nodeCount: Int
    public let groupCount: Int
    public let proxies: [String: ProxyNode]
    public let groupOrder: [String]
    public let leafOrder: [String]

    public init(
        valid: Bool = true,
        error: String? = nil,
        convertedYaml: String? = nil,
        nodeCount: Int = 0,
        groupCount: Int = 0,
        proxies: [String: ProxyNode] = [:],
        groupOrder: [String] = [],
        leafOrder: [String] = []
    ) {
        self.valid = valid
        self.error = error
        self.convertedYaml = convertedYaml
        self.nodeCount = nodeCount
        self.groupCount = groupCount
        self.proxies = proxies
        self.groupOrder = groupOrder
        self.leafOrder = leafOrder
    }

    private enum CodingKeys: String, CodingKey {
        case valid, error, convertedYaml, nodeCount, groupCount, proxies, groupOrder, leafOrder
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.valid = try c.decodeIfPresent(Bool.self, forKey: .valid) ?? false
        self.error = try c.decodeIfPresent(String.self, forKey: .error)
        self.convertedYaml = try c.decodeIfPresent(String.self, forKey: .convertedYaml)
        self.nodeCount = try c.decodeIfPresent(Int.self, forKey: .nodeCount) ?? 0
        self.groupCount = try c.decodeIfPresent(Int.self, forKey: .groupCount) ?? 0
        self.proxies = try c.decodeIfPresent([String: ProxyNode].self, forKey: .proxies) ?? [:]
        self.groupOrder = try c.decodeIfPresent([String].self, forKey: .groupOrder) ?? []
        self.leafOrder = try c.decodeIfPresent([String].self, forKey: .leafOrder) ?? []
    }
}

public enum PomeloDateParser {
    public static func parseISO8601(_ raw: String) -> Date? {
        if let d = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(raw) {
            return d
        }
        return try? Date.ISO8601FormatStyle(includingFractionalSeconds: false).parse(raw)
    }
}
