import Foundation
import KulvarConnect
import KulvarModel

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

    // MARK: - Days and weights

    /// Steps, sleep and its heart rate variability on the days from `first` to `last`. Polar has no resting heart rate
    /// of a single day.
    public func days(from first: Date, to last: Date) async throws -> [DailyHealth] {
        let day = 86_400.0
        var days: [Date: DailyHealth] = [:]
        // Which days have anything is asked first, because the details come one day at a time.
        for (from, to) in Self.ranges(first, last, Self.longestRange) {
            for date in try PolarDays.daysWithActivity(try await get("activity/list", query: Self.range(from, to))) {
                try Task.checkCancellation()
                // Polar gives the day after as well.
                let data = try await get("activity/list", query: Self.range(date, date + day) + [.init(name: "features", value: "samples")])
                if let steps = try PolarDays.steps(data)[date] { days[date, default: DailyHealth(day: date)].steps = steps }
            }
        }
        for (from, to) in Self.ranges(first, last, 28) {
            for night in try PolarDays.nights(try await get("sleeps", query: Self.range(from, to))) {
                try Task.checkCancellation()
                let data = try await get(
                    "sleeps", query: Self.range(night.day, night.day + day) + [.init(name: "features", value: "sleep-evaluation")])
                guard let known = try PolarDays.nights(data).first(where: { $0.day == night.day }) else { continue }
                var merged = days[night.day] ?? DailyHealth(day: night.day)
                (merged.sleep, merged.deepSleep) = (known.sleep, known.deepSleep)
                (merged.lightSleep, merged.remSleep) = (known.lightSleep, known.remSleep)
                days[night.day] = merged
            }
            let data = try await get("nightly-recharge-results", query: Self.range(from, to))
            for (date, value) in try PolarDays.variability(data) { days[date, default: DailyHealth(day: date)].variability = value }
        }
        return days.values.filter { !$0.isEmpty && $0.day >= first && $0.day <= last }.sorted { $0.day < $1.day }
    }

    public func weights(from first: Date, to last: Date) async throws -> [BodyWeight] {
        var weights: [BodyWeight] = []
        for (from, to) in Self.ranges(first, last, Self.longestRange) {
            // The calendar takes times where everything else here takes days.
            let query = [("from", from), ("to", to)].map { URLQueryItem(name: $0, value: Calendar.trainingDay($1) + "T00:00:00") }
            weights += try PolarDays.weights(try await get("calendar/list", query: query + [.init(name: "features", value: "weight")]))
        }
        return weights
    }

    /// Stretches of at most `length` days. Each ends on the day after its last.
    private static func ranges(_ first: Date, _ last: Date, _ length: Int) -> [(Date, Date)] {
        let end = last.addingTimeInterval(86_400)
        return stride(from: first, to: end, by: Double(length) * 86_400).map { ($0, min($0.addingTimeInterval(Double(length) * 86_400), end)) }
    }

    private static func range(_ from: Date, _ to: Date) -> [URLQueryItem] {
        [.init(name: "from", value: Calendar.trainingDay(from)), .init(name: "to", value: Calendar.trainingDay(to))]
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
