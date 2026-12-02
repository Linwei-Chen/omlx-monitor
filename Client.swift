import Foundation

enum MonitorError: LocalizedError {
    case auth, status(Int), format, badPort, invalidKey, invalidRecord, keychain(Int32)
    var errorDescription: String? {
        switch self {
        case .auth: return "认证失败，请在「连接与管理密钥…」中核对目标端口和管理密钥"
        case .status(let code): return "oMLX 活动接口返回 HTTP \(code)"
        case .format: return "无法识别 oMLX 活动接口的数据"
        case .badPort: return "端口必须是 1 到 65535 之间的整数"
        case .invalidKey: return "请输入有效的管理密钥"
        case .invalidRecord: return "监控器的钥匙串项目无效，请重新设置"
        case .keychain(let status): return "无法访问监控器的钥匙串项目（\(status)）"
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor ActivityClient {
    private let session: URLSession
    private let store: CredentialStore
    private let file: URL
    private var credential: MonitorCredential?
    private var revision: String?
    private struct Settings: Decodable {
        struct Server: Decodable { let port: Int? }
        struct Auth: Decodable { let api_key: String? }
        let server: Server?
        let auth: Auth?
    }
    private var settings: Settings?
    private var modified: Date?

    init(store: CredentialStore = MonitorKeychain(),
         file: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".omlx/settings.json"),
         configuration: URLSessionConfiguration = .ephemeral) {
        self.store = store
        self.file = file
        configuration.connectionProxyDictionary = [:]
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 3
        configuration.timeoutIntervalForResource = 4
        session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    private func independent() throws -> MonitorCredential? {
        let version = store.revision
        if revision != version {
            credential = try store.load()
            revision = version
        }
        return credential
    }

    func independentPort() throws -> Int? { try independent()?.port }

    func validateAndSave(port: Int, key: String) async throws {
        let candidate = try MonitorCredential(port: port, key: key)
        _ = try await request(port: candidate.port, key: candidate.key)
        try store.save(candidate)
        revision = nil
    }

    func useLocalSettings() throws {
        try store.remove()
        revision = nil
    }

    func fetch() async throws -> Activity {
        if let custom = try independent() { return try await request(port: custom.port, key: custom.key) }
        let attrs = try? FileManager.default.attributesOfItem(atPath: file.path)
        let date = attrs?[.modificationDate] as? Date
        if date != modified || settings == nil {
            settings = date == nil ? nil : try JSONDecoder().decode(Settings.self, from: Data(contentsOf: file))
            modified = date
        }
        return try await request(port: settings?.server?.port ?? 8000, key: settings?.auth?.api_key)
    }

    private func request(port: Int, key: String?) async throws -> Activity {
        guard (1...65535).contains(port) else { throw MonitorError.badPort }
        let url = URL(string: "http://127.0.0.1:\(port)/admin/api/activity")!
        var request = URLRequest(url: url)
        if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw MonitorError.auth }
        guard code == 200 else { throw MonitorError.status(code) }
        guard let activity = try? JSONDecoder().decode(Activity.self, from: data) else { throw MonitorError.format }
        return activity
    }
}
