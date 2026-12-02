import Foundation

// 固定的测试数据，仅用于内存中的模拟服务器。
private let responseJSON = Data(#"{"active_models":{"models":[]}}"#.utf8)
private final class FixtureProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.url?.host == "127.0.0.1" && request.url?.path == "/admin/api/activity")
        let expected = request.url?.port == 9876 ? "fixture-local" : "fixture-forward"
        let code = request.value(forHTTPHeaderField: "Authorization") == "Bearer " + expected ? 200 : 401
        let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: responseJSON)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private final class MemoryStore: CredentialStore {
    var revision = ""
    var saved: MonitorCredential?
    func load() throws -> MonitorCredential? { saved }
    func save(_ credential: MonitorCredential) throws { saved = credential; revision = UUID().uuidString }
    func remove() throws { saved = nil; revision = UUID().uuidString }
}

@main
struct ConnectionChecks {
    static func main() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let original = Data(#"{"server":{"port":9876},"auth":{"api_key":"fixture-local"}}"#.utf8)
        try original.write(to: file)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FixtureProtocol.self]
        let store = MemoryStore()
        let client = ActivityClient(store: store, file: file, configuration: config)
        _ = try await client.fetch()
        try await client.validateAndSave(port: 8000, key: "fixture-forward\n")
        let port = try await client.independentPort()
        precondition(port == 8000)
        _ = try await client.fetch()
        do {
            try await client.validateAndSave(port: 8001, key: "fixture-bad")
            preconditionFailure("错误密钥不能保存")
        } catch MonitorError.auth {}
        precondition(store.saved?.port == 8000)
        let after = try Data(contentsOf: file)
        precondition(original == after)
        do {
            _ = try MonitorCredential(port: 0, key: "fixture-forward")
            preconditionFailure("无效端口")
        } catch MonitorError.badPort {}
        do {
            _ = try MonitorCredential(port: 8000, key: "test\r\ninjected")
            preconditionFailure("无效密钥")
        } catch MonitorError.invalidKey {}
        // 独立模式与本机配置完全解耦。
        try Data("invalid json".utf8).write(to: file)
        _ = try await client.fetch()
        try original.write(to: file)
        try store.save(MonitorCredential(port: 8000, key: "fixture-wrong"))
        do {
            _ = try await client.fetch()
            preconditionFailure("独立认证失败时不能改用本机密钥")
        } catch MonitorError.auth {}
        try await client.useLocalSettings()
        precondition(store.saved == nil)
        _ = try await client.fetch()
        print("已验证独立认证、本机配置只读、无效凭据拒绝、轮换及恢复默认。")
    }
}
