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
        #expect(try await client.activities(start: 0).records.map(\.activity.isRace) == [true, nil])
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

    @Test func manyAtOnceShareOneToken() async throws {
        let transport = StubTransport { request, _ in (200, isTokenRequest(request) ? jwt : "[]") }
        let client = client(transport)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for page in 0..<6 { group.addTask { _ = try await client.activities(start: page * 100) } }
            try await group.waitForAll()
        }
        #expect(await transport.requests.filter(isTokenRequest).count == 1)
    }

    @Test func aTokenThatRanOutIsReplaced() async throws {
        let old = "e30.eyJleHAiOjE2MDAwMDAwMDB9.x"  // expired in 2020
        let transport = StubTransport { request, count in (200, isTokenRequest(request) ? (count == 1 ? old : jwt) : "[]") }
        let client = client(transport)
        try await client.checkKey()
        _ = try await client.activities(start: 0)
        #expect(await transport.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer \(jwt)")
    }

    /// Both were sent with the revoked token. The second refusal says nothing about the token that replaced it.
    @Test func aLateRefusalDoesNotThrowAwayTheNewToken() async throws {
        let fresh = jwt + "2"
        let transport = StubTransport { request, count in
            if isTokenRequest(request) { return (200, count == 1 ? jwt : fresh) }
            return (request.value(forHTTPHeaderField: "Authorization") == "Bearer \(jwt)" ? 401 : 200, "[]")
        }
        let client = client(transport)
        try await client.checkKey()
        async let one = client.activities(start: 0)
        async let two = client.activities(start: 100)
        _ = try await (one, two)
        #expect(await transport.requests.filter(isTokenRequest).count == 2)
    }

    @Test func waitsOutThrottling() async throws {
        let transport = StubTransport { request, count in
            isTokenRequest(request) ? (200, jwt) : (count == 2 ? 429 : 200, "[]")
        }
        #expect(try await client(transport).activities(start: 0).records.isEmpty)
    }

    @Test func survivesADroppedConnectionButNotALostOne() async throws {
        let dropping = GarminClient(apiKey: "k", transport: DroppingTransport(drops: 2), pacing: .immediate)
        #expect(try await dropping.activities(start: 0).records.isEmpty)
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
        let item = try #require(try await client.activities(start: 0).records.first)
        #expect(item.activity.sport == .run)
        #expect(item.activity.localStart.timeIntervalSince(item.activity.start) == 3 * 3600)
        #expect(item.activity.heartRateZoneSeconds == [0, 60, 0, 0, 0])
        #expect(item.activity.elevationGain == 0)
        #expect(!String(decoding: item.raw!, as: UTF8.self).contains("owner"))
    }
}

/// What Garmin says about one activity, in Kulvar's terms.
@Suite struct GarminRecordTests {
    private func item(_ id: Int, _ typeKey: String, _ fields: String) -> String {
        """
        {"activityId": \(id), "activityType": {"typeKey": "\(typeKey)"}, "startTimeGMT": "2026-12-29 08:12:13",
         "startTimeLocal": "2026-12-29 11:12:13", \(fields)}
        """
    }

    private func page(_ items: [String]) async throws -> GarminPage {
        let body = "[\(items.joined(separator: ","))]"
        return try await client(StubTransport { request, _ in (200, isTokenRequest(request) ? jwt : body) }).activities(start: 0)
    }

    private func record(_ typeKey: String, _ fields: String) async throws -> ActivityRecord {
        try #require(try await page([item(1, typeKey, fields)]).records.first)
    }

    @Test func bestsComeWithoutAPowerMeterThatWasLeftOut() async throws {
        let fields = #""fastestSplit_1000": 251.5, "maxAvgPower_60": 400, "maxAvgPower_5": 0"#
        #expect(Set(try await record("running", fields).bests) == [Best(.time, 1000, 251.5), Best(.power, 60, 400)])
        #expect(try await record("running", fields + #", "excludeFromPowerCurveReports": true"#).bests == [Best(.time, 1000, 251.5)])
    }

    /// The next page still has to begin after all that were sent.
    @Test func oneThatCannotBeReadDoesNotKeepTheOthersAway() async throws {
        let page = try await page([item(1, "running", #""distance": 5"#), #"{"activityId": 2}"#, item(3, "cycling", #""distance": 5"#)])
        #expect(page.records.map(\.activity.id) == [1, 3])
        #expect(page.received == 3)
        await #expect(throws: GarminError.unexpectedResponse) { try await self.page([#"{"activityId": 2}"#]) }
    }

    @Test func readsARunInUsefulUnits() async throws {
        let fields =
            """
            "averageRunningCadenceInStepsPerMinute": 166.4, "avgStrideLength": 110.8, "avgGroundContactTime": 260,
             "avgGroundContactBalance": 48.9, "avgVerticalOscillation": 10.35, "avgVerticalRatio": 9.7, "maxPower": 0,
             "minTemperature": 0, "maxTemperature": 4, "trainingEffectLabel": "TEMPO"
            """
        let readings = try await record("running", fields).readings
        #expect(readings.cadence == 166.4)
        #expect(abs(readings.strideLength! - 1.108) < 1e-9)
        #expect(readings.groundContact == 260)
        #expect(abs(readings.contactBalance! - 0.489) < 1e-9)
        #expect(abs(readings.verticalRatio! - 0.097) < 1e-9)
        #expect(readings.maxPower == nil, "zero is no reading")
        #expect(readings.temperature == 0...4)
        #expect(readings.benefit == "TEMPO")
        #expect(!(try await record("cycling", fields).readings.hasRunningForm))
        #expect(try await record("running", "\"avgStrokes\": 3").readings == Readings())
    }

}

@Suite struct GarminDayTests {
    private let first = Calendar.trainingDay("2026-09-01")!
    private let last = Calendar.trainingDay("2026-10-15")!

    /// As Garmin answers for someone who takes the watch off at night: every night is listed, with nothing in it.
    @Test func nightsWithoutAWatchAreNoNights() async throws {
        let transport = StubTransport { request, _ in
            if isTokenRequest(request) { return (200, jwt) }
            let path = request.url!.path()
            if path.hasSuffix("dailysummaries") {
                return (
                    200,
                    #"{"data":[{"calendarDate":"2026-09-01","movement":{"steps":8123},"heartRate":{"restingValue":48}},{"calendarDate":"2026-09-02","movement":{"steps":4000},"heartRate":{"restingValue":null}},{"calendarDate":"2026-09-03","movement":{"steps":0},"heartRate":null}]}"#
                )
            }
            if path.contains("/hrv/") { return (200, "null") }
            return (200, #"[{"calendarDate":null,"sleepTimeSeconds":null,"sleepNeed":{"calendarDate":"2026-09-01","actual":480}}]"#)
        }
        let days = try await client(transport).days(from: first, to: last)
        #expect(days == [DailyHealth(day: first, restingHeartRate: 48, steps: 8123), DailyHealth(day: first + 86_400, steps: 4000)])
        let sleep = await transport.requests.compactMap(\.url).filter { $0.path().contains("sleep") }.map { $0.query() ?? "" }
        #expect(sleep == ["startDate=2026-09-01&endDate=2026-09-28", "startDate=2026-09-29&endDate=2026-10-15"], "28 nights at once at most")
    }

    @Test func aNightHasItsPhasesAndVariability() async throws {
        let transport = StubTransport { request, _ in
            if isTokenRequest(request) { return (200, jwt) }
            let path = request.url!.path()
            if path.hasSuffix("dailysummaries") { return (200, #"{"data":[]}"#) }
            if path.contains("/hrv/") {
                return (
                    200,
                    #"{"hrvSummaries":[{"calendarDate":"2026-09-02","weeklyAvg":60,"lastNightAvg":58,"baseline":null,"status":"NONE"},{"calendarDate":"2026-09-03","weeklyAvg":60,"lastNightAvg":null}],"userProfilePk":1}"#
                )
            }
            return (
                200,
                #"[{"id":1,"calendarDate":"2026-09-02","sleepTimeSeconds":25200,"deepSleepSeconds":4000,"lightSleepSeconds":15000,"remSleepSeconds":6200,"awakeSleepSeconds":300}]"#
            )
        }
        let days = try await client(transport).days(from: first, to: first + 5 * 86_400)
        #expect(days == [DailyHealth(day: first + 86_400, sleep: 25_200, deepSleep: 4000, lightSleep: 15_000, remSleep: 6200, variability: 58)])
    }

    @Test func weightsComeInGrams() async throws {
        let transport = StubTransport { request, _ in
            isTokenRequest(request)
                ? (200, jwt)
                : (
                    200,
                    #"{"dailyWeightSummaries":[{"summaryDate":"2026-09-04","numOfWeightEntries":2,"latestWeight":{"calendarDate":"2026-09-04","weight":74250.0}},{"summaryDate":"2026-09-05","latestWeight":{"weight":null}}],"totalAverage":{"weight":null}}"#
                )
        }
        #expect(try await client(transport).weights(from: first, to: last) == [BodyWeight(day: first + 3 * 86_400, kilograms: 74.25)])
    }
}
