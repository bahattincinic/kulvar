import Foundation
import KulvarConnect

/// A person's own Polar API client, and the token Polar gave it once that person said yes.
public struct PolarCredentials: Codable, Equatable, Sendable {
    public var clientID: String
    public var clientSecret: String
    public var refreshToken: String?

    public init(clientID: String, clientSecret: String, refreshToken: String? = nil) {
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.refreshToken = refreshToken
    }
}

/// Keeps the credentials as one entry of a key store.
public struct PolarKeys: Sendable {
    private let store: any KeyStore

    public init(_ store: any KeyStore = KeychainKeyStore(service: "app.kulvar.polar-client", account: "polar")) {
        self.store = store
    }

    public func load() throws -> PolarCredentials? {
        try store.load().map { try JSONDecoder().decode(PolarCredentials.self, from: Data($0.utf8)) }
    }

    public func save(_ credentials: PolarCredentials) throws {
        try store.save(String(decoding: try JSONEncoder().encode(credentials), as: UTF8.self))
    }

    public func delete() throws { try store.delete() }
}

public enum PolarError: Error, Equatable {
    /// Polar refused the client ID or secret, or access was withdrawn.
    case refused
    /// The person closed the page or said no.
    case declined
    case rateLimited
    case http(status: Int)
    case unexpectedResponse
}
