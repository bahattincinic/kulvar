import Foundation
import KulvarConnect
import KulvarGarmin
import KulvarModel
import Testing

/// Answers requests from a closure and remembers them.
private actor StubTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let answer: @Sendable (URLRequest, Int) -> (Int, String)

    init(_ answer: @escaping @Sendable (URLRequest, Int) -> (Int, String)) { self.answer = answer }

    func send(_ request: URLRequest) -> (Data, HTTPURLResponse) {
        requests.append(request)
        let (status, body) = answer(request, requests.count)
        let response = HTTPURLResponse(
            url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (Data(body.utf8), response)
    }
}

/// Loses its first connections, as after a sleep.
private actor DroppingTransport: HTTPTransport {
    private var drops: Int
    init(drops: Int) { self.drops = drops }

    func send(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        if drops > 0 {
            drops -= 1
            throw URLError(.networkConnectionLost)
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (Data((isTokenRequest(request) ? jwt : "[]").utf8), response)
    }
}

private let jwt = "e30.eyJleHAiOjQxMDI0NDQ4MDB9.x"  // expires in 2100
private func isTokenRequest(_ request: URLRequest) -> Bool { request.httpMethod == "POST" }
private func client(_ transport: StubTransport) -> GarminClient {
    GarminClient(apiKey: "secret", transport: transport, pacing: .immediate)
}

@Suite struct GarminClientTests {
    @Test func exchangesTheKeyOnceAndReusesTheToken() async throws {
        let transport = StubTransport { request, _ in (200, isTokenRequest(request) ? jwt : "[]") }
        let client = client(transport)
        _ = try await client.activities(start: 0)
        _ = try await client.activities(start: 100)

        let requests = await transport.requests
        #expect(requests.count == 3)
        #expect(requests[0].value(forHTTPHeaderField: "Authorization") == "ApiKey secret")
        #expect(requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer \(jwt)")
        #expect(requests[2].url?.query() == "start=100&limit=100")
    }

    @Test func readsWhatWasMarkedAsARace() async throws {
        let list = ["race", "training"].enumerated().map { id, event in
            """
            {"activityId": \(id), "activityType": {"typeKey": "running"}, "startTimeGMT": "2026-12-29 08:12:13",
             "startTimeLocal": "2026-12-29 11:12:13", "eventType": {"typeKey": "\(event)"}}
            """
        }
        let client = client(StubTransport { request, _ in (200, isTokenRequest(request) ? jwt : "[\(list.joined(separator: ","))]") })
        #expect(try await client.activities(start: 0).map(\.activity.isRace) == [true, nil])
    }

    @Test func reportsARefusedKey() async {
        let client = client(StubTransport { _, _ in (401, "") })
        await #expect(throws: GarminError.invalidKey) { try await client.checkKey() }
    }

    @Test func replacesARevokedToken() async throws {
        let transport = StubTransport { request, count in
            isTokenRequest(request) ? (200, jwt) : (count == 2 ? 401 : 200, "[]")
        }
        _ = try await client(transport).activities(start: 0)
        #expect(await transport.requests.map(isTokenRequest) == [true, false, true, false])
    }

    @Test func waitsOutThrottling() async throws {
        let transport = StubTransport { request, count in
            isTokenRequest(request) ? (200, jwt) : (count == 2 ? 429 : 200, "[]")
        }
        #expect(try await client(transport).activities(start: 0).isEmpty)
    }

    @Test func survivesADroppedConnectionButNotALostOne() async throws {
        let dropping = GarminClient(apiKey: "k", transport: DroppingTransport(drops: 2), pacing: .immediate)
        #expect(try await dropping.activities(start: 0).isEmpty)
        let lost = GarminClient(apiKey: "k", transport: DroppingTransport(drops: 9), pacing: .immediate)
        await #expect(throws: URLError.self) { try await lost.activities(start: 0) }
    }

    @Test func givesUpWhenThrottlingDoesNotEnd() async {
        let client = client(StubTransport { request, _ in isTokenRequest(request) ? (200, jwt) : (429, "") })
        await #expect(throws: GarminError.rateLimited) { try await client.activities(start: 0) }
    }

    @Test func anActivityWithoutAFileIsNotAnError() async throws {
        let client = client(StubTransport { request, _ in isTokenRequest(request) ? (200, jwt) : (404, "") })
        #expect(try await client.fitFile(for: 1) == nil)
        #expect(try await client.activityExists(1) == false)
    }

    @Test func readsAnActivityAndDropsOwnerDetails() async throws {
        let body = """
            [{"activityId": 7, "activityName": "Morning", "activityType": {"typeKey": "trail_running"},
              "startTimeGMT": "2026-12-28 22:30:00", "startTimeLocal": "2026-12-29 01:30:00",
              "duration": 3600.5, "distance": 10000.0, "hrTimeInZone_2": 60.0,
              "ownerFullName": "Somebody", "ownerId": 5}]
            """
        let client = client(StubTransport { request, _ in (200, isTokenRequest(request) ? jwt : body) })
        let item = try #require(try await client.activities(start: 0).first)
        #expect(item.activity.sport == .run)
        #expect(item.activity.localStart.timeIntervalSince(item.activity.start) == 3 * 3600)
        #expect(item.activity.heartRateZoneSeconds == [0, 60, 0, 0, 0])
        #expect(item.activity.elevationGain == 0)
        #expect(!String(decoding: item.json, as: UTF8.self).contains("owner"))
    }
}
