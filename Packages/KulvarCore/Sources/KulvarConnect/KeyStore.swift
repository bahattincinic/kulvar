import Foundation
import Security

/// Where a key lives between launches.
public protocol KeyStore: Sendable {
    func load() throws -> String?
    func save(_ key: String) throws
    func delete() throws
}

public struct KeychainError: Error, Equatable {
    public var status: OSStatus
}

public struct KeychainKeyStore: KeyStore {
    private let service: String
    private let account: String

    public init(service: String = "app.kulvar.garmin-key", account: String = "garmin") {
        self.service = service
        self.account = account
    }

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    public func load() throws -> String? {
        var request = query
        request[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw KeychainError(status: status) }
        return String(decoding: data, as: UTF8.self)
    }

    public func save(_ key: String) throws {
        try delete()
        var item = query
        item[kSecValueData] = Data(key.utf8)
        // Readable for background sync after the first unlock, and never copied to another device's backup.
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status)
        }
    }
}

/// Forgets everything on exit. For demo mode and tests.
public final class InMemoryKeyStore: KeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var key: String?

    public init(_ key: String? = nil) { self.key = key }
    public func load() -> String? { lock.withLock { key } }
    public func save(_ key: String) { lock.withLock { self.key = key } }
    public func delete() { lock.withLock { key = nil } }
}
