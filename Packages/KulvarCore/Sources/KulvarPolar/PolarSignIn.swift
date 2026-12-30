import Foundation

/// Polar's permission page. It sends people back to a page of Kulvar's website, which opens the app again, because
/// Polar only promises to return to web addresses.
public struct PolarSignIn: Equatable, Sendable {
    public static let redirectURL = URL(string: "https://bahattincinic.github.io/kulvar/polar.html")!
    public static let callbackScheme = "kulvar-polar"

    public var url: URL
    private let state: String

    public init(clientID: String, state: String = UUID().uuidString) {
        self.state = state
        url = URL(string: "https://auth.polar.com/oauth/authorize")!.appending(queryItems: [
            .init(name: "response_type", value: "code"), .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: Self.redirectURL.absoluteString),
            .init(name: "scope", value: "training_sessions:read sports:read"), .init(name: "state", value: state),
        ])
    }

    /// The code Polar sent along. An answer to a question that was not asked is not accepted.
    public func code(from callback: URL) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw PolarError.unexpectedResponse }
        if let error = value("error") { throw error == "access_denied" ? PolarError.declined : .refused }
        guard let code = value("code"), !code.isEmpty else { throw PolarError.unexpectedResponse }
        return code
    }
}
