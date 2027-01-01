import Foundation
import KulvarConnect
import KulvarModel

/// A stand-in for Polar's servers with the training of the demo athlete, in the format the real ones use. Only the
/// client secret "wrong-key" is refused.
public actor DemoPolar: HTTPTransport {
    public static let refusedSecret = "wrong-key"

    /// What the permission page would send back: for training only, and for sleep, steps and weight too.
    public static let code = "demo-code", codeWithExtras = "demo-code-extras"

    private let athlete: DemoAthlete
    private let delay: Duration
    private var refreshes = 0
    private var allowsExtras = false

    public init(now: Date = Calendar.trainingNow(), delay: Duration = .zero) {
        athlete = DemoAthlete(now: now)
        self.delay = delay
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await Task.sleep(for: delay)
        let url = request.url!
        let authorization = request.value(forHTTPHeaderField: "Authorization") ?? ""
        if url.path() == "/oauth/token" { return try token(url, authorization, request.httpBody ?? Data()) }
        guard authorization == "Bearer demo-access" else { return try respond(url, 401) }
        if url.path().hasSuffix("/sports/list") {
            return try respond(url, 200, Self.sports.map { ["id": ["id": $0.key], "name": $0.value] })
        }
        if let body = days(url) { return try allowsExtras ? respond(url, 200, body) : respond(url, 403) }
        guard url.path().hasSuffix("/training-sessions/list") else { return try respond(url, 404) }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func date(_ name: String) -> Date? {
            query.first { $0.name == name }?.value.flatMap { try? Date($0 + "Z", strategy: .iso8601) }
        }
        let withDetails = query.contains { $0.name == "features" }
        guard let from = date("from"), let to = date("to"), to.timeIntervalSince(from) <= (withDetails ? 1 : 90) * 86_400
        else { return try respond(url, 400) }
        let sessions = athlete.activities.filter { $0.localStart >= from && $0.localStart < to }
        return try respond(url, 200, ["trainingSessions": sessions.map { json($0, withDetails: withDetails) }])
    }

    /// Details come for one day at a time only, and the end of a range is not in it.
    private func days(_ url: URL) -> [String: Any]? {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func day(_ name: String) -> Date? { query.first { $0.name == name }?.value.flatMap { Calendar.trainingDay($0) } }
        guard let from = day("from"), let to = day("to") else { return nil }
        let isDetailed = query.contains { $0.name == "features" }
        let body = DemoBody(athlete)
        let days = body.days.filter { $0.day >= from && $0.day < to }
        func date(_ day: Date) -> String { Calendar.trainingDay(day) }
        func seconds(_ value: Double?) -> String { "\(Int(value ?? 0))s" }
        switch url.path() {
        case let path where path.hasSuffix("/activity/list"):
            guard !isDetailed || days.count <= 1 else { return nil }
            return [
                "activities": [
                    "activityDays": days.map { item -> [String: Any] in
                        guard isDetailed else { return ["date": date(item.day)] }
                        let steps: [String: Any] = ["startTime": "00:00:00", "interval": 60000, "steps": [Int(item.steps ?? 0)]]
                        return ["date": date(item.day), "activitiesPerDevice": [["activitySamples": [["stepSamples": steps]]]]]
                    }
                ]
            ]
        case let path where path.hasSuffix("/sleeps"):
            guard !isDetailed || days.count <= 1 else { return nil }
            return [
                "nightSleeps": days.map { item -> [String: Any] in
                    guard isDetailed else { return ["sleepDate": date(item.day)] }
                    let phases = ["deep": seconds(item.deepSleep), "light": seconds(item.lightSleep), "rem": seconds(item.remSleep)]
                    return ["sleepDate": date(item.day), "sleepEvaluation": ["asleepDuration": seconds(item.sleep), "phaseDurations": phases]]
                }
            ]
        case let path where path.hasSuffix("/nightly-recharge-results"):
            return [
                "nightlyRechargeResults": [
                    "nightlyRechargeResults": days.map {
                        ["sleepResultDate": date($0.day), "meanNightlyRecoveryRmssd": Int($0.variability ?? 0)] as [String: Any]
                    }
                ]
            ]
        case let path where path.hasSuffix("/calendar/list"):
            return [
                "data": [
                    "entries": body.weights.filter { $0.day >= from && $0.day < to }.map {
                        ["weight": ["dateTime": date($0.day) + "T07:30:00", "value": $0.kilograms] as [String: Any]]
                    }
                ]
            ]
        default: return nil
        }
    }

    /// Like Polar, takes each refresh token only once.
    private func token(_ url: URL, _ authorization: String, _ body: Data) throws -> (Data, HTTPURLResponse) {
        let form = String(decoding: body, as: UTF8.self)
        let pair = Data(base64Encoded: authorization.replacingOccurrences(of: "Basic ", with: "")) ?? Data()
        let isRefused = String(decoding: pair, as: UTF8.self).hasSuffix(":\(Self.refusedSecret)")
        let isKnown = form.contains("code=\(Self.code)") || form.contains("refresh_token=demo-refresh-\(refreshes)")
        guard !isRefused, isKnown else { return try respond(url, isRefused ? 401 : 400) }
        refreshes += 1
        if form.contains("code=\(Self.code)") { allowsExtras = form.contains("code=\(Self.codeWithExtras)") }
        return try respond(
            url, 200,
            [
                "access_token": "demo-access", "refresh_token": "demo-refresh-\(refreshes)", "token_type": "bearer", "expires_in": 3599,
            ])
    }

    private static let sports = [
        1: "RUNNING", 2: "CYCLING", 15: "STRENGTH_TRAINING", 103: "POOL_SWIMMING", 3: "WALKING", 83: "OTHER_INDOOR",
        71: "YOGA", 72: "PILATES", 73: "DANCING",
    ]

    private static func sport(_ activity: Activity) -> [String: Any] {
        switch activity.sport {
        case .run: ["id": "1"]
        case .ride: ["id": "2"]
        case .swim: ["id": "103"]
        case .strength: ["id": "15"]
        case .walk: ["id": "3"]
        case .yoga: ["id": "71"]
        case .pilates: ["id": "72"]
        case .dance: ["id": "73"]
        case .multisport, .other: ["id": "83"]
        }
    }

    private func respond(_ url: URL, _ status: Int, _ body: Any? = nil) throws -> (Data, HTTPURLResponse) {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
        return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    private static func text(_ date: Date) -> String {
        date.formatted(
            Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateTimeSeparator(.standard)
                .time(includingFractionalSeconds: true))
    }

    private func json(_ activity: Activity, withDetails: Bool) -> [String: Any] {
        let start = Self.text(activity.localStart)
        var session: [String: Any] = [
            "identifier": ["id": "demo-\(activity.id)"], "modified": start, "startTime": start, "name": activity.name,
            "durationMillis": Int(activity.duration * 1000), "sport": Self.sport(activity),
            "timezoneOffsetMinutes": Int(activity.localStart.timeIntervalSince(activity.start) / 60),
        ]
        if activity.distance > 0 { session["distanceMeters"] = activity.distance }
        session["calories"] = activity.calories.map { Int($0) }
        session["hrAvg"] = activity.averageHeartRate.map { Int($0) }
        session["hrMax"] = activity.maxHeartRate.map { Int($0) }
        var exercise: [String: Any] = [
            "startTime": start, "sport": Self.sport(activity), "ascentMeters": activity.elevationGain,
        ]
        if withDetails { exercise.merge(details(of: activity)) { $1 } }
        session["exercises"] = [exercise]
        return session
    }

    private func details(of activity: Activity) -> [String: Any] {
        let track = athlete.track(for: activity)
        let offset = activity.localStart.timeIntervalSince(activity.start)
        var details: [String: Any] = ["trainingLoadReport": ["cardioLoad": activity.trainingLoad ?? 0]]
        if let first = track.samples.first, let second = track.samples.dropFirst().first {
            let step = second.time.timeIntervalSince(first.time) * 1000
            func series(_ type: String, _ value: KeyPath<Track.Sample, Double?>) -> [String: Any]? {
                guard track.samples.contains(where: { $0[keyPath: value] != nil }) else { return nil }
                return [
                    "type": type, "intervalMillis": step,
                    "values": track.samples.map { $0[keyPath: value].map { $0 as Any } ?? "NaN" },
                ]
            }
            var samples: [String: Any] = [
                "samples": [
                    series("HEART_RATE", \.heartRate), series("DISTANCE", \.distance),
                    series("LEFT_CRANK_CURRENT_POWER", \.power),
                ].compactMap { $0 }
            ]
            if !track.lengths.isEmpty {
                samples["swimmingPhases"] = [
                    "startTime": Self.text(activity.localStart),
                    "phases": track.lengths.map { length in
                        [
                            "startOffsetMillis": Int(length.start.timeIntervalSince(activity.start) * 1000),
                            "durationMillis": Int(length.duration * 1000), "style": "FREESTYLE", "strokes": length.strokes ?? 0,
                        ] as [String: Any]
                    },
                ]
            }
            details["samples"] = samples
            let points = track.samples.compactMap { sample -> [String: Any]? in
                guard let latitude = sample.latitude, let longitude = sample.longitude else { return nil }
                return [
                    "latitude": latitude, "longitude": longitude, "altitude": sample.altitude ?? 0,
                    "elapsedMillis": Int(sample.time.timeIntervalSince(first.time) * 1000),
                ]
            }
            if !points.isEmpty {
                details["routes"] = ["route": ["startTime": Self.text(first.time.addingTimeInterval(offset)), "wayPoints": points]]
            }
        }
        details["laps"] = [
            "autoLaps": track.laps.map { lap -> [String: Any] in
                var json: [String: Any] = [
                    "splitTimeMillis": Int((lap.start.timeIntervalSince(activity.start) + lap.duration) * 1000),
                    "durationMillis": Int(lap.duration * 1000), "distanceMeters": lap.distance,
                ]
                if let rate = lap.averageHeartRate {
                    json["statistics"] = ["statistics": [["type": "STATISTICS_TYPE_HEART_RATE", "avg": rate]]]
                }
                return json
            }
        ]
        if let power = activity.averagePower {
            details["statistics"] = ["statistics": [["type": "STATISTICS_TYPE_POWER", "avg": power]]]
        }
        details["zones"] = [("HEART_RATE", activity.heartRateZoneSeconds), ("POWER", activity.powerZoneSeconds)]
            .filter { !$0.1.isEmpty }.map { type, seconds in
                [
                    "type": "ZONE_TYPE_\(type)",
                    "zones": seconds.enumerated().map { ["lowerLimit": 90 + $0.offset * 20, "inZone": Int($0.element * 1000)] },
                ] as [String: Any]
            }
        return details
    }
}
