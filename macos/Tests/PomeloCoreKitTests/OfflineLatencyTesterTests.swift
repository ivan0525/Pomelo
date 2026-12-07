import Dispatch
import Foundation
import Network
import Testing
@testable import PomeloCoreKit

@Suite("OfflineLatencyTester")
struct OfflineLatencyTesterTests {
    @Test("REJECT returns -1 immediately")
    func rejectReturnsTimeout() async {
        let delay = await OfflineLatencyTester.measureNodeDelay(
            nodeName: "REJECT",
            proxies: [:],
            delayTestUrl: "http://www.gstatic.com/generate_204"
        )
        #expect(delay == -1)
    }

    @Test("Measures positive RTT against reachable local TCP listener")
    func measuresReachableTcpListener() async throws {
        let queue = DispatchQueue(label: "test.tcp.listener")
        let listener = try NWListener(using: .tcp, on: .any)
        let box = ListenerBox(listener: listener)
        defer { box.cancel() }

        let port = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<UInt16, Error>) in
            listener.newConnectionHandler = { conn in
                conn.start(queue: queue)
            }
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if let assignedPort = listener.port?.rawValue {
                        box.resumeSuccess(cont, port: assignedPort)
                    }
                case .failed(let err):
                    box.resumeFailure(cont, error: err)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }

        let node = ProxyNode(
            name: "LocalNode",
            type: "Vless",
            server: "127.0.0.1",
            port: Int(port)
        )
        let delay = await OfflineLatencyTester.measureNodeDelay(
            nodeName: "LocalNode",
            proxies: ["LocalNode": node],
            delayTestUrl: "http://www.gstatic.com/generate_204"
        )
        #expect(delay > 0)
    }

    @Test("Closed loopback port fails TCP but records RST RTT for UDP-only protocols")
    func closedPortBehaviorForTcpVsUdpOnly() async throws {
        let unusedPort = try findEphemeralUnusedPort()

        let tcpDelay = await OfflineLatencyTester.measureTcpDelay(
            host: "127.0.0.1",
            port: Int(unusedPort),
            isUdpOnlyProtocol: false,
            timeoutSeconds: 2.0
        )
        #expect(tcpDelay == -1)

        let hy2Node = ProxyNode(
            name: "Hy2Node",
            type: "Hysteria2",
            server: "127.0.0.1",
            port: Int(unusedPort)
        )
        let selectorGroup = ProxyNode(
            name: "Proxy",
            type: "Selector",
            now: "Hy2Node",
            all: ["Hy2Node"]
        )
        let proxies: [String: ProxyNode] = [
            "Proxy": selectorGroup,
            "Hy2Node": hy2Node,
        ]

        let hy2Delay = await OfflineLatencyTester.measureNodeDelay(
            nodeName: "Proxy",
            proxies: proxies,
            delayTestUrl: "http://www.gstatic.com/generate_204"
        )
        #expect(hy2Delay > 0)
    }

    @Test("measureBatch probes multiple nodes concurrently and returns results for all")
    func batchMeasurement() async throws {
        let unusedPort = try findEphemeralUnusedPort()
        let proxies: [String: ProxyNode] = [
            "Reject": ProxyNode(name: "Reject", type: "Reject"),
            "Hy2": ProxyNode(name: "Hy2", type: "Hysteria2", server: "127.0.0.1", port: Int(unusedPort)),
            "TcpDead": ProxyNode(name: "TcpDead", type: "Vless", server: "127.0.0.1", port: Int(unusedPort)),
        ]
        let results = await OfflineLatencyTester.measureBatch(
            leafNames: ["Reject", "Hy2", "TcpDead", "Hy2"],
            proxies: proxies,
            delayTestUrl: "http://www.gstatic.com/generate_204",
            maxConcurrency: 4
        )
        #expect(results["Reject"] == -1)
        #expect((results["Hy2"] ?? -1) > 0)
        #expect(results["TcpDead"] == -1)
        #expect(results.count == 3)
    }

    private func findEphemeralUnusedPort() throws -> UInt16 {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        defer { close(fd) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bindRes = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindRes == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }

        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameRes = withUnsafeMutablePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &len)
            }
        }
        guard nameRes == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        return UInt16(bigEndian: addr.sin_port)
    }
}

private final class ListenerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false
    private let listener: NWListener

    init(listener: NWListener) {
        self.listener = listener
    }

    func resumeSuccess(_ cont: CheckedContinuation<UInt16, Error>, port: UInt16) {
        let ok = lock.withLock { () -> Bool in
            guard !resumed else { return false }
            resumed = true
            return true
        }
        if ok { cont.resume(returning: port) }
    }

    func resumeFailure(_ cont: CheckedContinuation<UInt16, Error>, error: Error) {
        let ok = lock.withLock { () -> Bool in
            guard !resumed else { return false }
            resumed = true
            return true
        }
        if ok { cont.resume(throwing: error) }
    }

    func cancel() {
        listener.cancel()
    }
}
