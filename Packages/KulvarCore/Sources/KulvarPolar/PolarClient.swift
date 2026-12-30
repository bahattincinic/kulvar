import Foundation
import KulvarConnect

/// Reads one person's training from the Polar AccessLink Dynamic API v4.
public actor PolarClient {
    /// The longest range Polar lists at once. With details it is a single day.
    public static let longestRange = 90

    private static let tokenURL = URL(string: "https://auth.polar.com/oauth/token")!
    private static let baseURL = URL(string: "https://www.polaraccesslink.com/v4/data")!
    /// Polar allows 3000 requests in 15 minutes.
    public static let pacing = PacedTransport.Pacing(interval: .milliseconds(350), firstRetry: .seconds(5), retries: 5)

    private struct Token {
        var value: String
        var expires: Date
    }

    private let keys: PolarKeys
    private let transport: PacedTransport
    private var credentials: PolarCredentials
    private var token: Token?
    private var refresh: Task<Token, any Error>?

    public init(
        _ credentials: PolarCredentials, keys: PolarKeys, transport: any HTTPTransport,
        pacing: PacedTransport.Pacing = PolarClient.pacing
    ) {
        self.credentials = credentials
        self.keys = keys
        self.transport = PacedTransport(transport, pacing: pacing)
    }

    /// Turns the code of the permission page into lasting access.
    public func signIn(code: String) async throws {
        token = try await requestToken([
            "grant_type": "authorization_code", "code": code,
            "redirect_uri": PolarSignIn.redirectURL.absoluteString,
        ])
        guard credentials.refreshToken != nil else { throw PolarError.unexpectedResponse }
    }

    /// Sessions that start on the days from `start` until just before `end`, both wall-clock days.
    public func sessions(from start: Date, to end: Date, withDetails: Bool = false) async throws -> [PolarSession] {
        // Polar only takes times here, although it documents days.
        let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
            .dateTimeSeparator(.standard).time(includingFractionalSeconds: false)
        var query = [
            URLQueryItem(name: "from", value: start.formatted(style)), URLQueryItem(name: "to", value: end.formatted(style)),
        ]
        if withDetails {
            query += ["samples", "routes", "laps", "zones", "statistics", "training-load-report"].map {
                URLQueryItem(name: "features", value: $0)
            }
        }
        return try PolarSession.list(from: try await get("training-sessions/list", query: query))
    }

    /// Polar's name for each sport, such as ROAD_RUNNING, by its number.
    public func sports() async throws -> [String: String] {
        try PolarSport.names(from: try await get("sports/list"))
    }

    // MARK: - Requests

    private func get(_ path: String, query: [URLQueryItem] = []) async throws -> Data {
        var url = Self.baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let value = try await accessToken()
        request.setValue("Bearer \(value)", forHTTPHeaderField: "Authorization")
        do {
            return try await transport.send(request)
        } catch HTTPFailure.status(401) {
            if token?.value == value { token = nil }
            request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
            do { return try await transport.send(request) } catch let failure as HTTPFailure { throw Self.error(failure) }
        } catch let failure as HTTPFailure {
            throw Self.error(failure)
        }
    }

    private static func error(_ failure: HTTPFailure) -> PolarError {
        switch failure {
        case .notFound: .http(status: 404)
        case .rateLimited: .rateLimited
        case .status(401), .status(403): .refused
        case .status(let status): .http(status: status)
        }
    }

    private func accessToken() async throws -> String {
        if let token, token.expires > .now.addingTimeInterval(120) { return token.value }
        // Every refresh replaces the refresh token, so two at once would lose access. The task is not tied to the
        // caller either: a sync stopped at this moment must not lose the new token.
        if let refresh { return try await refresh.value.value }
        guard let old = credentials.refreshToken else { throw PolarError.refused }
        let task = Task { try await requestToken(["grant_type": "refresh_token", "refresh_token": old]) }
        refresh = task
        defer { refresh = nil }
        let fresh = try await task.value
        token = fresh
        return fresh.value
    }

    private func requestToken(_ form: [String: String]) async throws -> Token {
        var request = URLRequest(url: Self.tokenURL)
        request.httpMethod = "POST"
        let pair = Data("\(credentials.clientID):\(credentials.clientSecret)".utf8).base64EncodedString()
        request.setValue("Basic \(pair)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        request.httpBody = Data(
            form.sorted { $0.key < $1.key }.map { name, value in
                "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: safe) ?? "")"
            }.joined(separator: "&").utf8)
        let data: Data
        do {
            // Only once: a second try with a used code or token would be refused.
            data = try await transport.send(request, retries: false)
        } catch HTTPFailure.status(400) {
            throw PolarError.refused
        } catch let failure as HTTPFailure {
            throw Self.error(failure)
        }
        struct Answer: Decodable {
            var access_token: String
            var refresh_token: String?
            var expires_in: Double?
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw PolarError.unexpectedResponse }
        if let refreshToken = answer.refresh_token {
            credentials.refreshToken = refreshToken
            try keys.save(credentials)
        }
        return Token(value: answer.access_token, expires: .now.addingTimeInterval(answer.expires_in ?? 3600))
    }
}
