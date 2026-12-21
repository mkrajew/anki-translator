import Foundation
import Security

public enum KeychainError: Error, Equatable, Sendable {
    case unexpectedStatus(OSStatus)
    case invalidData
}

/// Generic passwords in the Keychain (`kSecClassGenericPassword`), one item per `service` + `account`.
public struct KeychainStore: Sendable {
    /// Well-known accounts used by the app.
    public enum Account {
        public static let ankiWebUsername = "ankiweb.username"
        public static let ankiWebPassword = "ankiweb.password"
        public static let ankiWebSession = "ankiweb.session"
        public static let openAIAPIKey = "openai.apiKey"
    }

    public let service: String
    /// Keychain access group (shared by the app and the Share Extension); `nil` = the default group of the process.
    public let accessGroup: String?

    public init(service: String = "com.mkrajew.AnkiTranslator", accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    /// Adds or replaces the value.
    public func setData(_ data: Data, for account: String) throws {
        let query = baseQuery(account)
        let attributes: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    public func data(for account: String) throws -> Data? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { throw KeychainError.invalidData }
            return data
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public func setString(_ value: String, for account: String) throws {
        try setData(Data(value.utf8), for: account)
    }

    public func string(for account: String) throws -> String? {
        guard let data = try data(for: account) else { return nil }
        guard let value = String(data: data, encoding: .utf8) else { throw KeychainError.invalidData }
        return value
    }

    /// Removes the value; no error when it does not exist.
    public func remove(_ account: String) throws {
        let status = SecItemDelete(baseQuery(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func baseQuery(_ account: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        return query
    }

    /// The access group new items land in (the first `keychain-access-groups` entitlement), found by adding
    /// and removing a probe item; `nil` when the process has no such group (unsigned build, tests on macOS).
    public static func defaultAccessGroup() -> String? {
        let probe: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.mkrajew.AnkiTranslator.probe",
            kSecAttrAccount as String: UUID().uuidString,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemAdd(probe as CFDictionary, &result) == errSecSuccess,
              let attributes = result as? [String: Any] else { return nil }
        var delete = probe
        delete[kSecReturnAttributes as String] = nil
        SecItemDelete(delete as CFDictionary)
        return attributes[kSecAttrAccessGroup as String] as? String
    }
}
