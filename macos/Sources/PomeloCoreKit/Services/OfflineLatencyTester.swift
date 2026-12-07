import Dispatch
import Foundation
import Network

/// Measures node latency even while the core VPN process is stopped, using TCP
/// connect handshake RTT (or TCP RST RTT for UDP/QUIC protocols such as Hysteria2 / TUIC / WireGuard).
public enum OfflineLatencyTester: Sendable {
    public static let udpOnlyProtocols: Set<String> = [
        "hysteria2",
        "hy2",
        "hysteria",
        "tuic",
        "wireguard",
        "wg",
    ]

    private final class ProbeGate: @unchecked Sendable {
        private let lock = NSLock()
        private var resolved = false
        private var timeoutWorkItem: DispatchWorkItem?
        private let connection: NWConnection
        private let continuation: CheckedContinuation<Int, Never>

        init(connection: NWConnection, continuation: CheckedContinuation<Int, Never>) {
            self.connection = connection
            self.continuation = continuation
        }

        func installTimeout(on queue: DispatchQueue, seconds: Double) {
            let item = DispatchWorkItem { [weak self] in
                self?.finish(with: -1)
            }
            lock.withLock {
                if !resolved {
                    timeoutWorkItem = item
                    queue.asyncAfter(deadline: .now() + seconds, execute: item)
                }
            }
        }

        func finish(with delayMs: Int) {
            let shouldResume = lock.withLock { () -> Bool in
                guard !resolved else { return false }
                resolved = true
                timeoutWorkItem?.cancel()
                timeoutWorkItem = nil
                return true
            }
            guard shouldResume else { return }
            connection.stateUpdateHandler = nil
            connection.cancel()
            continuation.resume(returning: delayMs)
        }
    }

    public static func measureTcpDelay(
        host: String,
        port: Int,
        isUdpOnlyProtocol: Bool = false,
        timeoutSeconds: Double = 5.0
    ) async -> Int {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty,
              (1...65535).contains(port),
              let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            return -1
        }

        let start = ContinuousClock.now
        let queue = DispatchQueue(label: "com.pomelo.latency.\(UUID().uuidString)", qos: .utility)

        return await withCheckedContinuation { continuation in
            let connection = NWConnection(
                host: NWEndpoint.Host(trimmedHost),
                port: nwPort,
                using: .tcp
            )
            let gate = ProbeGate(connection: connection, continuation: continuation)

            connection.stateUpdateHandler = { state in
                let elapsed = ContinuousClock.now - start
                let elapsedMs = max(
                    1,
                    min(
                        99_999,
                        Int(elapsed.components.seconds * 1000)
                            + Int(elapsed.components.attoseconds / 1_000_000_000_000_000)
                    )
                )

                switch state {
                case .ready:
                    gate.finish(with: elapsedMs)

                case .waiting(let err):
                    if case .posix(let code) = err, code == .ECONNREFUSED {
                        if isUdpOnlyProtocol, elapsedMs < Int(timeoutSeconds * 900) {
                            gate.finish(with: elapsedMs)
                        } else {
                            gate.finish(with: -1)
                        }
                    }

                case .failed(let err):
                    if isUdpOnlyProtocol,
                       case .posix(let code) = err,
                       code == .ECONNREFUSED,
                       elapsedMs < Int(timeoutSeconds * 900) {
                        gate.finish(with: elapsedMs)
                    } else {
                        gate.finish(with: -1)
                    }

                case .cancelled:
                    gate.finish(with: -1)

                default:
                    break
                }
            }

            gate.installTimeout(on: queue, seconds: timeoutSeconds)
            connection.start(queue: queue)
        }
    }

    public static func measureNodeDelay(
        nodeName: String,
        proxies: [String: ProxyNode],
        delayTestUrl: String
    ) async -> Int {
        var visited: Set<String> = []
        return await measureNodeDelayInternal(
            nodeName: nodeName,
            proxies: proxies,
            delayTestUrl: delayTestUrl,
            visited: &visited
        )
    }

    private static func measureNodeDelayInternal(
        nodeName: String,
        proxies: [String: ProxyNode],
        delayTestUrl: String,
        visited: inout Set<String>
    ) async -> Int {
        guard visited.insert(nodeName).inserted else { return -1 }

        let upper = nodeName.uppercased()
        if upper == "REJECT" {
            return -1
        }
        if upper == "DIRECT" {
            let parsed = URL(string: delayTestUrl)
            let host = (parsed?.host?.isEmpty == false) ? parsed!.host! : "www.gstatic.com"
            let port = parsed?.port ?? (parsed?.scheme?.lowercased() == "https" ? 443 : 80)
            return await measureTcpDelay(host: host, port: port)
        }

        guard let node = proxies[nodeName] else {
            return -1
        }

        if node.isGroup {
            let mode: ProxyMode = upper == "GLOBAL" ? .global : .rule
            let resolved = ResolvedOutbound.resolve(proxies: proxies, groupOrder: [nodeName], mode: mode)
            let target = resolved.leafNodeName
            if target != nodeName, !target.isEmpty {
                return await measureNodeDelayInternal(
                    nodeName: target,
                    proxies: proxies,
                    delayTestUrl: delayTestUrl,
                    visited: &visited
                )
            }
            return -1
        }

        guard let server = node.server, !server.isEmpty,
              let port = node.port, port > 0 else {
            return -1
        }

        let isUdpOnly = udpOnlyProtocols.contains(node.type.lowercased())
        return await measureTcpDelay(host: server, port: port, isUdpOnlyProtocol: isUdpOnly)
    }

    public static func measureBatch(
        leafNames: [String],
        proxies: [String: ProxyNode],
        delayTestUrl: String,
        maxConcurrency: Int = 8
    ) async -> [String: Int] {
        var seen: Set<String> = []
        let uniqueNames = leafNames.filter { seen.insert($0).inserted }
        guard !uniqueNames.isEmpty else { return [:] }

        let concurrency = max(1, maxConcurrency)
        var results: [String: Int] = [:]

        await withTaskGroup(of: (String, Int).self) { group in
            var iterator = uniqueNames.makeIterator()

            for _ in 0..<min(concurrency, uniqueNames.count) {
                if let next = iterator.next() {
                    group.addTask {
                        let delay = await measureNodeDelay(
                            nodeName: next,
                            proxies: proxies,
                            delayTestUrl: delayTestUrl
                        )
                        return (next, delay)
                    }
                }
            }

            while let (name, delay) = await group.next() {
                results[name] = delay
                if let next = iterator.next() {
                    group.addTask {
                        let d = await measureNodeDelay(
                            nodeName: next,
                            proxies: proxies,
                            delayTestUrl: delayTestUrl
                        )
                        return (next, d)
                    }
                }
            }
        }

        return results
    }
}
