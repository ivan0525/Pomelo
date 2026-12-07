import Foundation
import Testing
@testable import PomeloCoreKit

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (resp, data) = try handler(request)
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@Suite("MihomoAPIClient", .serialized)
struct MihomoAPIClientTests {
    private func makeClient() -> MihomoAPIClient {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: cfg)
        return MihomoAPIClient(baseURL: "127.0.0.1:19090", secret: "test-secret", session: session)
    }

    @Test("Builds authenticated WebSocket URLs")
    func websocketURI() {
        let client = makeClient()
        let url = client.buildWebSocketURL(path: "/connections", queryParameters: ["interval": "1000"])
        #expect(url?.scheme == "ws")
        #expect(url?.host == "127.0.0.1")
        #expect(url?.port == 19090)
        #expect(url?.path == "/connections")
        let query = url?.query ?? ""
        #expect(query.contains("token=test-secret"))
        #expect(query.contains("interval=1000"))
    }

    @Test("Fetches version, proxies, connections, and selects proxy")
    func apiRequests() async throws {
        MockURLProtocol.handler = { req in
            #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer test-secret")
            let url = req.url!
            let path = url.path

            let responseData: Data
            if path == "/version" {
                responseData = Data(#"{"version":"v1.19.34","meta":true}"#.utf8)
            } else if path == "/proxies" {
                responseData = Data(#"""
                {
                  "proxies": {
                    "Proxy": {"name":"Proxy","type":"Selector","now":"Tokyo-01","all":["Tokyo-01","DIRECT"]},
                    "Tokyo-01": {"name":"Tokyo-01","type":"vless","udp":true,"history":[{"delay":42}]}
                  }
                }
                """#.utf8)
            } else if path == "/proxies/Proxy" && req.httpMethod == "PUT" {
                responseData = Data()
            } else if path == "/proxies/Tokyo-01/delay" {
                responseData = Data(#"{"delay":58}"#.utf8)
            } else if path == "/connections" {
                responseData = Data(#"""
                {"downloadTotal":2048,"uploadTotal":512,"memory":123456,"connections":[]}
                """#.utf8)
            } else {
                responseData = Data("{}".utf8)
            }

            let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (http, responseData)
        }

        let client = makeClient()
        let version = try await client.getVersion()
        #expect(version.version == "v1.19.34")
        #expect(version.meta == true)

        let proxies = try await client.getProxies()
        #expect(proxies["Proxy"]?.now == "Tokyo-01")
        #expect(proxies["Tokyo-01"]?.shortProtocolTag == "VLESS")
        #expect(proxies["Tokyo-01"]?.latestDelay == 42)

        try await client.selectProxy(groupName: "Proxy", proxyName: "Tokyo-01")
        let delay = await client.testProxyDelay(proxyName: "Tokyo-01", url: "http://www.gstatic.com/generate_204")
        #expect(delay == 58)

        let conns = try await client.getConnections()
        #expect(conns.downloadTotal == 2048)
        #expect(conns.memory == 123456)
    }
}
