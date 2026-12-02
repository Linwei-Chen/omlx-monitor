import Foundation

enum MonitorError: LocalizedError {
    case auth, status(Int), format, badPort
    var errorDescription: String? {
        switch self {
        case .auth: return "oMLX 拒绝认证，请核对当前用户的 oMLX 设置"
        case .status(let code): return "oMLX 活动接口返回 HTTP \(code)"
        case .format: return "无法识别 oMLX 活动接口的数据"
        case .badPort: return "oMLX 设置中的端口无效"
        }
    }
}

final class ActivityClient: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.connectionProxyDictionary = [:]
        c.httpShouldSetCookies = false
        c.urlCredentialStorage = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 3
        c.timeoutIntervalForResource = 4
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    private struct Settings: Decodable {
        struct Server: Decodable { let port: Int? }
        struct Auth: Decodable { let api_key: String? }
        let server: Server?
        let auth: Auth?
    }
    private let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".omlx/settings.json")
    private var settings: Settings?
    private var modified: Date?

    func fetch() async throws -> Activity {
        let attrs = try? FileManager.default.attributesOfItem(atPath: file.path)
        let date = attrs?[.modificationDate] as? Date
        if date != modified || settings == nil {
            settings = date == nil ? nil : try JSONDecoder().decode(Settings.self, from: Data(contentsOf: file))
            modified = date
        }
        let port = settings?.server?.port ?? 8000
        guard (1...65535).contains(port) else { throw MonitorError.badPort }
        let url = URL(string: "http://127.0.0.1:\(port)/admin/api/activity")!
        var request = URLRequest(url: url)
        if let key = settings?.auth?.api_key, !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw MonitorError.auth }
        guard code == 200 else { throw MonitorError.status(code) }
        guard let activity = try? JSONDecoder().decode(Activity.self, from: data) else { throw MonitorError.format }
        return activity
    }
}
