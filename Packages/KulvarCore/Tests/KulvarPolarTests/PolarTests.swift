import Foundation
import KulvarConnect
import KulvarModel
import Testing

@testable import KulvarPolar

/// Answers from a closure and remembers what it was asked.
private actor StubTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let answer: @Sendable (URLRequest, Int) -> (Int, String)

    init(_ answer: @escaping @Sendable (URLRequest, Int) -> (Int, String)) { self.answer = answer }

    func send(_ request: URLRequest) -> (Data, HTTPURLResponse) {
        requests.append(request)
        let (status, body) = answer(request, requests.count)
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private func isToken(_ request: URLRequest) -> Bool { request.url?.host() == "auth.polar.com" }
private func form(_ request: URLRequest) -> String { String(decoding: request.httpBody ?? Data(), as: UTF8.self) }
private let start = Date(timeIntervalSince1970: 1_772_409_600)  // 2026-03-02

private func makeClient(_ transport: StubTransport, refreshToken: String? = "old") -> (PolarClient, PolarKeys) {
    let keys = PolarKeys(InMemoryKeyStore())
    let credentials = PolarCredentials(clientID: "12345", clientSecret: "verySecret", refreshToken: refreshToken)
    return (PolarClient(credentials, keys: keys, transport: transport, pacing: .immediate), keys)
}

@Suite struct PolarSignInTests {
    @Test func theAnswerMustBelongToTheQuestion() throws {
        let signIn = PolarSignIn(clientID: "12345", state: "abc")
        #expect(signIn.url.query()?.contains("client_id=12345") == true)
        #expect(try signIn.code(from: URL(string: "kulvar-polar://done?code=xyz&state=abc")!) == "xyz")
        #expect(throws: PolarError.unexpectedResponse) {
            try signIn.code(from: URL(string: "kulvar-polar://done?code=xyz&state=other")!)
        }
        #expect(throws: PolarError.declined) {
            try signIn.code(from: URL(string: "kulvar-polar://done?error=access_denied&state=abc")!)
        }
    }

    @Test func theCodeBecomesLastingAccess() async throws {
        let transport = StubTransport { _, _ in (200, #"{"access_token":"a","refresh_token":"r1","expires_in":3599}"#) }
        let (client, keys) = makeClient(transport, refreshToken: nil)
        try await client.signIn(code: "x y")
        let request = try #require(await transport.requests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic MTIzNDU6dmVyeVNlY3JldA==")
        #expect(form(request).contains("code=x%20y&grant_type=authorization_code"))
        #expect(try keys.load()?.refreshToken == "r1")
    }

    @Test func aWrongSecretIsRefusedAndNotTriedAgain() async {
        let transport = StubTransport { _, _ in (401, "") }
        let (client, _) = makeClient(transport)
        await #expect(throws: PolarError.refused) { try await client.signIn(code: "x") }
        #expect(await transport.requests.count == 1)
    }
}

@Suite struct PolarClientTests {
    @Test func aNewRefreshTokenReplacesTheOldOneOnce() async throws {
        let transport = StubTransport { request, count in
            isToken(request)
                ? (200, #"{"access_token":"a","refresh_token":"new\#(count)","expires_in":3599}"#) : (200, "{}")
        }
        let (client, keys) = makeClient(transport)
        // Both need a token at the same time.
        async let first = client.sessions(from: start, to: start + 86_400)
        async let second = client.sessions(from: start, to: start + 86_400)
        _ = try await (first, second)
        #expect(await transport.requests.filter(isToken).count == 1)
        #expect(try keys.load()?.refreshToken == "new1")
    }

    @Test func aTokenThatNoLongerWorksIsReplaced() async throws {
        let transport = StubTransport { request, count in
            isToken(request)
                ? (200, #"{"access_token":"a\#(count)","refresh_token":"r","expires_in":3599}"#) : count == 2 ? (401, "") : (200, "[]")
        }
        let (client, _) = makeClient(transport)
        #expect(try await client.sports().isEmpty)
        #expect(await transport.requests.count == 4)
    }

    @Test func detailsAreAskedForByDay() async throws {
        let transport = StubTransport { request, _ in
            isToken(request) ? (200, #"{"access_token":"a","refresh_token":"r"}"#) : (200, "{}")
        }
        let (client, _) = makeClient(transport)
        _ = try await client.sessions(from: start, to: start + 86_400, withDetails: true)
        let query = try #require(await transport.requests.last?.url?.query())
        #expect(query.hasPrefix("from=2026-03-02T00:00:00&to=2026-03-03T00:00:00&features=samples&features=routes"))
    }
}

@Suite struct PolarSessionTests {
    private static let json = #"""
        {"trainingSessions": [{
          "identifier": {"id": "ca78db47-1755"}, "modified": "2026-03-02T18:31:05.120",
          "startTime": "2026-03-02T17:30:00.500", "durationMillis": 1200000, "distanceMeters": 2000.0,
          "calories": 350, "recoveryTimeMillis": "7200000", "hrAvg": 140, "hrMax": 165, "timezoneOffsetMinutes": 180,
          "sport": {"id": "27"},
          "exercises": [{
            "startTime": "2026-03-02T17:30:00.500", "ascentMeters": 12.5, "sport": {"id": 27},
            "trainingLoadReport": {"cardioLoad": 80.5},
            "samples": {"samples": [
              {"type": "HEART_RATE", "intervalMillis": 1000, "values": [120, "NaN", 0, 123]},
              {"type": "DISTANCE", "intervalMillis": 600000, "values": [0, 1000, 2000]},
              {"type": "LEFT_CRANK_CURRENT_POWER", "intervalMillis": 1000, "values": [100, 110]},
              {"type": "RIGHT_CRANK_CURRENT_POWER", "intervalMillis": 1000, "values": [90, 95]}]},
            "routes": {"route": {"startTime": "2026-03-02T17:30:00.500", "wayPoints": [
              {"longitude": 29.0, "latitude": 41.0, "altitude": 10.0}, {"longitude": 29.001, "latitude": 41.0, "elapsedMillis": 1000}]}},
            "laps": {"laps": [
              {"splitTimeMillis": 600000, "durationMillis": 600000, "distanceMeters": 1000,
               "statistics": {"statistics": [{"type": "STATISTICS_TYPE_HEART_RATE", "avg": 130}]}},
              {"splitTimeMillis": 1200000, "durationMillis": 600000, "distanceMeters": 1000}]},
            "zones": [{"type": "ZONE_TYPE_HEART_RATE", "zones": [
              {"lowerLimit": 120, "higherLimit": 140, "inZone": 900000}, {"lowerLimit": 100, "higherLimit": 120}]}]
          }]
        }]}
        """#

    private func session() throws -> PolarSession { try #require(try PolarSession.list(from: Data(Self.json.utf8)).first) }

    @Test func aSessionBecomesAnActivity() throws {
        let activity = try #require(try session().activity(sports: ["27": "TRAIL_RUNNING"]) { "A \($0)" })
        #expect(activity.name == "A trail_running")
        #expect(activity.sport == .run)
        #expect(activity.localStart.timeIntervalSince(activity.start) == 10_800)
        #expect(activity.duration == 1200)
        #expect(activity.elevationGain == 12.5)
        #expect(activity.trainingLoad == 80.5)
        // In the order of effort, whatever order they came in.
        #expect(activity.heartRateZoneSeconds == [0, 900])
    }

    @Test func readingsLandAtTheirOwnTime() throws {
        let session = try session()
        let begin = try #require(session.localStart).addingTimeInterval(-10_800)
        let recording = session.recording
        #expect(recording.heartRate.map(\.value) == [120, 123])
        #expect(recording.heartRate.last?.time == begin + 3)
        #expect(recording.power.map(\.value) == [190, 205])
        #expect(recording.places.map(\.time) == [begin, begin + 1])
        let laps = try #require(session.track(sport: .run)?.laps)
        #expect(laps.map(\.start) == [begin, begin + 600])
        #expect(laps[0].averageHeartRate == 130)
        #expect(session.recording.fastestTimes(over: [1000])[1000] == 600)
    }

    @Test func aSessionWithNextToNothingIsStillRead() throws {
        let json = #"{"trainingSessions":[{"identifier":{"id":"1"},"startTime":"2026-03-02T17:30:00"}]}"#
        let session = try #require(try PolarSession.list(from: Data(json.utf8)).first)
        let activity = try #require(session.activity(sports: [:]) { _ in "Other" })
        #expect(activity.sport == .other)
        #expect(session.track(sport: .other) == nil)
        #expect(try PolarSession.list(from: Data("{}".utf8)).isEmpty)
    }

    @Test(arguments: [
        ("ROAD_RUNNING", Sport.run), ("ULTRARUNNING_RUNNING", .run), ("MOUNTAIN_BIKING", .ride), ("GRAVEL_CYCLING", .ride),
        ("MOTORCYCLING", .other), ("POOL_SWIMMING", .swim), ("TRIATHLON_SWIMMING", .swim), ("TRIATHLON", .multisport),
        ("NORDIC_WALKING", .walk), ("YOGA", .yoga), ("PILATES", .pilates), ("LATIN_DANCING", .dance), ("STRENGTH_TRAINING", .strength), ("LES_MILLS_GRIT_STRENGTH", .other),
    ])
    func polarSportsFindTheirFamily(name: String, sport: Sport) {
        #expect(Sport(garminTypeKey: PolarSport.typeKey(name)) == sport)
    }

    @Test func theSportListComesInTwoShapes() throws {
        let list = #"[{"id":{"id":1},"name":"RUNNING"}]"#
        #expect(try PolarSport.names(from: Data(list.utf8)) == ["1": "RUNNING"])
        #expect(try PolarSport.names(from: Data(#"{"sports":\#(list)}"#.utf8)) == ["1": "RUNNING"])
    }
}
