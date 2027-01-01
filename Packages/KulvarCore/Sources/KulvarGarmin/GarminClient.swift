import Foundation
import KulvarConnect
import KulvarFIT
import KulvarModel

/// Reads one person's data from the Garmin Connect Personal API. Requests go out one at
/// a time with a pause between them, because Garmin does not publish its rate limit.
public actor GarminClient {
    public static let maximumPageSize = 100

    private let baseURL = URL(string: "https://personal.connectapi.garmin.com")!
    private let apiKey: String
    private let transport: PacedTransport
    private var token: AccessToken?
    private var refresh: Task<AccessToken, any Error>?

    public typealias Pacing = PacedTransport.Pacing

    public init(apiKey: String, transport: any HTTPTransport, pacing: Pacing = .polite) {
        self.apiKey = apiKey
        self.transport = PacedTransport(transport, pacing: pacing)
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

    // MARK: - Days and weights

    /// The longest range Garmin answers for nights, and one it answers for everything else.
    static let longestSleepRange = 28
    static let longestRange = 364

    /// Steps, resting heart rate, sleep and its heart rate variability on the days from `first` to `last`.
    public func days(from first: Date, to last: Date) async throws -> [DailyHealth] {
        var days = GarminDays()
        for (from, to) in Self.ranges(first, last, Self.longestRange) {
            try days.addSummaries(
                try await get(
                    "usersummary-service/v2/dailysummaries",
                    query: [.init(name: "startDate", value: from), .init(name: "endDate", value: to)]))
            // An account that never had any gets an empty answer.
            if let data = try await getIfThere("hrv-service/hrv/daily/\(from)/\(to)") { try days.addVariability(data) }
        }
        for (from, to) in Self.ranges(first, last, Self.longestSleepRange) {
            try days.addSleep(
                try await get(
                    "sleep-service/sleep/dailySleepSummariesByDate",
                    query: [.init(name: "startDate", value: from), .init(name: "endDate", value: to)]))
        }
        return days.all
    }

    public func weights(from first: Date, to last: Date) async throws -> [BodyWeight] {
        var weights: [BodyWeight] = []
        for (from, to) in Self.ranges(first, last, Self.longestRange) {
            let data = try await getIfThere("weight-service/weight/range/\(from)/\(to)", query: [.init(name: "includeAll", value: "true")])
            if let data { weights += try GarminDays.weights(data) }
        }
        return weights
    }

    private static func ranges(_ first: Date, _ last: Date, _ length: Int) -> [(String, String)] {
        stride(from: first, through: last, by: Double(length) * 86_400).map { from in
            (Calendar.trainingDay(from), Calendar.trainingDay(min(from.addingTimeInterval(Double(length - 1) * 86_400), last)))
        }
    }

    private func getIfThere(_ path: String, query: [URLQueryItem] = []) async throws -> Data? {
        do {
            let data = try await get(path, query: query)
            return data.isEmpty ? nil : data
        } catch GarminError.notFound { return nil }
    }

    // MARK: - Requests

    private func get(_ path: String, query: [URLQueryItem] = [], accept: String = "application/json")
        async throws -> Data
    {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue(accept, forHTTPHeaderField: "Accept")

        let value = try await accessToken()
        request.setValue("Bearer \(value)", forHTTPHeaderField: "Authorization")
        do {
            return try await send(request)
        } catch GarminError.http(status: 401) {
            // A token can be revoked before it expires. One fresh token settles whether the key still works.
            // Another request may have fetched it already.
            if token?.value == value { token = nil }
            request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
            return try await send(request)
        }
    }

    private func accessToken() async throws -> String {
        if let token, token.isUsable(at: .now) { return token.value }
        // Whoever comes while one is on its way waits for that one. It is not tied to the first caller, whose end must
        // not fail the others.
        if let refresh { return try await refresh.value.value }
        let task = Task { try await requestToken() }
        refresh = task
        defer { refresh = nil }
        let fresh = try await task.value
        token = fresh
        return fresh.value
    }

    private func requestToken() async throws -> AccessToken {
        var request = URLRequest(
            url: baseURL.appending(path: "personalapitoken-service/personal-api/personal-api-key/token"))
        request.httpMethod = "POST"
        request.setValue("ApiKey \(apiKey)", forHTTPHeaderField: "Authorization")
        do {
            guard let token = AccessToken(response: try await send(request)) else {
                throw GarminError.unexpectedResponse
            }
            return token
        } catch GarminError.http(status: 400), GarminError.http(status: 401), GarminError.http(status: 403) {
            throw GarminError.invalidKey
        }
    }

    private func send(_ request: URLRequest) async throws -> Data {
        do {
            return try await transport.send(request)
        } catch let failure as HTTPFailure {
            throw switch failure {
            case .notFound: GarminError.notFound
            case .rateLimited: GarminError.rateLimited
            case .status(let status): GarminError.http(status: status)
            }
        }
    }
}
