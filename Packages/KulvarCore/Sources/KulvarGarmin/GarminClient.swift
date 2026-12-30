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
