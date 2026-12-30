import Foundation
import KulvarFIT
import KulvarModel

/// Reads one person's data from the Garmin Connect Personal API. Being an actor, it sends one request at
/// a time and keeps a pause between them, because Garmin does not publish its rate limit.
public actor GarminClient {
    public static let maximumPageSize = 100

    private let baseURL = URL(string: "https://personal.connectapi.garmin.com")!
    private let apiKey: String
    private let transport: any HTTPTransport
    private let pacing: Pacing
    private var token: AccessToken?
    private var nextRequest = ContinuousClock.now

    public struct Pacing: Sendable {
        public var interval: Duration
        public var firstRetry: Duration
        public var retries: Int

        public init(interval: Duration, firstRetry: Duration, retries: Int) {
            self.interval = interval
            self.firstRetry = firstRetry
            self.retries = retries
        }

        public static let polite = Pacing(interval: .seconds(1), firstRetry: .seconds(5), retries: 5)
        public static let immediate = Pacing(interval: .zero, firstRetry: .zero, retries: 2)
    }

    public init(apiKey: String, transport: any HTTPTransport, pacing: Pacing = .polite) {
        self.apiKey = apiKey
        self.transport = transport
        self.pacing = pacing
    }

    /// Throws `GarminError.invalidKey` when Garmin does not accept the key.
    public func checkKey() async throws { _ = try await accessToken() }

    /// A page of activities, newest first.
    public func activities(start: Int, limit: Int = maximumPageSize) async throws -> [GarminActivity] {
        let data = try await get(
            "activitylist-service/activities/search/activities",
            query: [.init(name: "start", value: "\(start)"), .init(name: "limit", value: "\(limit)")])
        return try GarminActivity.list(from: data)
    }

    public func activityExists(_ id: Int64) async throws -> Bool {
        do {
            _ = try await get("activity-service/activity/\(id)")
            return true
        } catch GarminError.notFound {
            return false
        }
    }

    /// The original FIT file, or nil when the activity has none, as with ones typed in by hand.
    public func fitFile(for id: Int64) async throws -> Data? {
        do {
            let archive = try await get("download-service/files/activity/\(id)", accept: "*/*")
            guard !archive.isEmpty else { return nil }
            return try ZipArchive.firstEntry(withSuffix: ".fit", in: archive)
        } catch GarminError.notFound {
            return nil
        }
    }

    // MARK: - Requests

    private func get(_ path: String, query: [URLQueryItem] = [], accept: String = "application/json")
        async throws -> Data
    {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue(accept, forHTTPHeaderField: "Accept")

        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        do {
            return try await send(request)
        } catch GarminError.http(status: 401) {
            // A token can be revoked before it expires. One fresh token settles whether the key still works.
            token = nil
            request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
            return try await send(request)
        }
    }

    private func accessToken() async throws -> String {
        if let token, token.isUsable(at: .now) { return token.value }
        var request = URLRequest(
            url: baseURL.appending(path: "personalapitoken-service/personal-api/personal-api-key/token"))
        request.httpMethod = "POST"
        request.setValue("ApiKey \(apiKey)", forHTTPHeaderField: "Authorization")
        do {
            guard let token = AccessToken(response: try await send(request)) else {
                throw GarminError.unexpectedResponse
            }
            self.token = token
            return token.value
        } catch GarminError.http(status: 400), GarminError.http(status: 401), GarminError.http(status: 403) {
            throw GarminError.invalidKey
        }
    }

    /// Sends with pacing, and retries throttling, server trouble and dropped connections with growing pauses.
    private func send(_ request: URLRequest) async throws -> Data {
        var wait = pacing.firstRetry
        for attempt in 0...pacing.retries {
            try await takeTurn()
            let (data, response): (Data, HTTPURLResponse)
            do {
                (data, response) = try await transport.send(request)
            } catch let error as URLError where error.code == .networkConnectionLost && attempt < pacing.retries {
                // What a computer that slept in the middle of a request wakes up to.
                try await Task.sleep(for: wait)
                wait *= 2
                continue
            }
            switch response.statusCode {
            case 200..<300: return data
            case 404: throw GarminError.notFound
            case 429, 500...599:
                guard attempt < pacing.retries else {
                    throw response.statusCode == 429
                        ? GarminError.rateLimited : GarminError.http(status: response.statusCode)
                }
                let asked = response.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
                try await Task.sleep(for: asked.map { .seconds(min($0, 600)) } ?? wait)
                wait *= 2
            default: throw GarminError.http(status: response.statusCode)
            }
        }
        throw GarminError.rateLimited
    }

    /// Reserves the next slot before sleeping, so overlapping callers line up behind each other.
    private func takeTurn() async throws {
        let slot = max(nextRequest, .now)
        nextRequest = slot + pacing.interval
        try await Task.sleep(until: slot, clock: .continuous)
    }
}
