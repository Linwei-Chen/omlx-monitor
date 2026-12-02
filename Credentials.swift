import Foundation
import Security

struct MonitorCredential: Codable {
    let port: Int
    let key: String

    init(port: Int, key: String) throws {
        guard (1...65535).contains(port) else { throw MonitorError.badPort }
        let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else {
            throw MonitorError.invalidKey
        }
        self.port = port
        self.key = value
    }
}

protocol CredentialStore {
    var revision: String { get }
    func load() throws -> MonitorCredential?
    func save(_ credential: MonitorCredential) throws
    func remove() throws
}

struct MonitorKeychain: CredentialStore {
    private let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "local.omlx.speedmeter.monitor-auth",
        kSecAttrAccount as String: "activity",
        kSecAttrSynchronizable as String: false
    ]
    // 此偏好只保存轮换标记，让已打开的监控器及时发现另一个进程的设置变更。
    private let defaults = UserDefaults.standard
    private let revisionKey = "monitorCredentialRevision"
    var revision: String { defaults.string(forKey: revisionKey) ?? "" }

    func load() throws -> MonitorCredential? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw MonitorError.keychain(status) }
        guard let data = result as? Data,
              let record = try? JSONDecoder().decode(MonitorCredential.self, from: data) else {
            throw MonitorError.invalidRecord
        }
        return try MonitorCredential(port: record.port, key: record.key)
    }

    func save(_ credential: MonitorCredential) throws {
        let fields: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(credential),
                                     kSecAttrLabel as String: "oMLX Monitor · 管理密钥"]
        var status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(fields) { _, new in new } as CFDictionary, nil)
            if status == errSecDuplicateItem { status = SecItemUpdate(query as CFDictionary, fields as CFDictionary) }
        }
        guard status == errSecSuccess else { throw MonitorError.keychain(status) }
        defaults.set(UUID().uuidString, forKey: revisionKey)
    }

    func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw MonitorError.keychain(status) }
        defaults.set(UUID().uuidString, forKey: revisionKey)
    }
}
