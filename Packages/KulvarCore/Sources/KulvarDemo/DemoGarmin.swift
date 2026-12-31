import Foundation
import KulvarConnect
import KulvarFIT
import KulvarGarmin
import KulvarModel

/// A stand-in for Garmin's servers. It answers the same requests in the same formats, so demo mode and the
/// end-to-end tests run through the real client, ZIP and FIT code. Only the key "wrong-key" is refused.
public struct DemoGarmin: HTTPTransport {
    public static let refusedKey = "wrong-key"

    private let athlete: DemoAthlete
    private let delay: Duration

    public init(now: Date = Calendar.trainingNow(), delay: Duration = .zero) {
        athlete = DemoAthlete(now: now)
        self.delay = delay
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await Task.sleep(for: delay)
        let url = request.url!
        let authorization = request.value(forHTTPHeaderField: "Authorization") ?? ""
        let path = url.path()
        if path.hasSuffix("/personal-api-key/token") {
            let refused = authorization == "ApiKey \(Self.refusedKey)"
            return refused ? respond(url, 401) : respond(url, 200, Data(Self.token.utf8))
        }
        guard authorization == "Bearer \(Self.token)" else { return respond(url, 401) }
        if path.hasSuffix("/search/activities") {
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func number(_ name: String) -> Int { query.first { $0.name == name }?.value.flatMap(Int.init) ?? 0 }
            let page = athlete.activities.dropFirst(number("start")).prefix(number("limit"))
            return respond(url, 200, try JSONSerialization.data(withJSONObject: page.map(Self.json)))
        }
        if let body = try days(url) { return respond(url, 200, body) }
        guard let id = Int64(url.lastPathComponent),
            let activity = athlete.activities.first(where: { $0.id == id })
        else { return respond(url, 404) }
        if path.contains("/download-service/") {
            let fit = FITWriter.data(for: athlete.track(for: activity))
            return respond(url, 200, ZipArchive.storing(fit, as: "\(id)_ACTIVITY.fit"))
        }
        return respond(url, 200, try JSONSerialization.data(withJSONObject: Self.json(activity)))
    }

    /// Steps, nights and weights, each in an answer of its own as with Garmin.
    private func days(_ url: URL) throws -> Data? {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let ends = query.filter { $0.name.hasSuffix("Date") }.compactMap(\.value) + url.pathComponents.suffix(2)
        guard ends.count >= 2, let first = Calendar.trainingDay(ends[0]), let last = Calendar.trainingDay(ends[1]) else { return nil }
        let body = DemoBody(athlete)
        let days = body.days.filter { $0.day >= first && $0.day <= last }
        func date(_ day: Date) -> String { Calendar.trainingDay(day) }
        let answer: Any
        switch url.path() {
        case let path where path.hasSuffix("/v2/dailysummaries"):
            answer = [
                "data": days.map {
                    ["calendarDate": date($0.day), "movement": ["steps": $0.steps ?? 0], "heartRate": ["restingValue": $0.restingHeartRate ?? 0]]
                        as [String: Any]
                }
            ]
        case let path where path.contains("/hrv/daily/"):
            answer = ["hrvSummaries": days.map { ["calendarDate": date($0.day), "lastNightAvg": $0.variability ?? 0] as [String: Any] }]
        case let path where path.hasSuffix("/dailySleepSummariesByDate"):
            answer = days.map {
                [
                    "calendarDate": date($0.day), "sleepTimeSeconds": $0.sleep ?? 0, "deepSleepSeconds": $0.deepSleep ?? 0,
                    "lightSleepSeconds": $0.lightSleep ?? 0, "remSleepSeconds": $0.remSleep ?? 0,
                ] as [String: Any]
            }
        case let path where path.contains("/weight/range/"):
            answer = [
                "dailyWeightSummaries": body.weights.filter { $0.day >= first && $0.day <= last }.map {
                    ["summaryDate": date($0.day), "latestWeight": ["weight": $0.kilograms * 1000]] as [String: Any]
                }
            ]
        default: return nil
        }
        return try JSONSerialization.data(withJSONObject: answer)
    }

    /// An unsigned JWT that expires in 2100.
    private static let token = "e30.\(Data(#"{"exp":4102444800}"#.utf8).base64EncodedString()).demo"

    private func respond(_ url: URL, _ status: Int, _ body: Data = Data()) -> (Data, HTTPURLResponse) {
        (body, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    /// What only some watches and sensors measure. Lengths are in centimetres.
    private static func technique(_ activity: Activity) -> [String: Any] {
        guard let speed = activity.averageSpeed else { return ["totalSets": 18, "totalReps": 164] }
        switch activity.sport {
        case .run:
            return [
                "averageRunningCadenceInStepsPerMinute": 168 + (speed - 3) * 10, "maxRunningCadenceInStepsPerMinute": 186,
                "avgStrideLength": speed / 2.82 * 100, "avgGroundContactTime": 250 - (speed - 3) * 30,
                "avgGroundContactBalance": 49.6, "avgVerticalOscillation": 8.9, "avgVerticalRatio": 8.9 / (speed / 2.82),
                "avgGradeAdjustedSpeed": speed * 1.02, "avgRespirationRate": 34,
            ]
        case .ride:
            return [
                "averageBikingCadenceInRevPerMinute": 84, "maxBikingCadenceInRevPerMinute": 112,
                "trainingStressScore": activity.duration / 60, "intensityFactor": 0.81,
                "maxPower": (activity.averagePower ?? 0) * 4.1, "minTemperature": 11, "maxTemperature": 24,
            ]
        case .swim:
            return [
                "averageSwolf": 42, "averageSwimCadenceInStrokesPerMinute": 27, "avgStrokes": 15.4, "avgStrokeDistance": 162,
                "poolLength": 2500,
            ]
        default: return [:]
        }
    }

    private static func json(_ activity: Activity) -> [String: Any] {
        let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
            .dateTimeSeparator(.space).time(includingFractionalSeconds: false)
        var json: [String: Any] = [
            "activityId": activity.id, "activityName": activity.name,
            "activityType": ["typeKey": activity.typeKey],
            "startTimeGMT": activity.start.formatted(style),
            "startTimeLocal": activity.localStart.formatted(style),
            "duration": activity.duration, "distance": activity.distance,
            "elevationGain": activity.elevationGain, "manualActivity": false,
        ]
        json["movingDuration"] = activity.movingDuration
        json["averageSpeed"] = activity.averageSpeed
        json["averageHR"] = activity.averageHeartRate
        json["maxHR"] = activity.maxHeartRate
        json["avgPower"] = activity.averagePower
        json["normPower"] = activity.normalizedPower
        json["calories"] = activity.calories
        json["activityTrainingLoad"] = activity.trainingLoad
        json["locationName"] = activity.locationName
        for (index, seconds) in activity.heartRateZoneSeconds.enumerated() {
            json["hrTimeInZone_\(index + 1)"] = seconds
        }
        for (index, seconds) in activity.powerZoneSeconds.enumerated() {
            json["powerTimeInZone_\(index + 1)"] = seconds
        }
        if let power = activity.averagePower {
            let bests = [
                1: 4.1, 5: 3.9, 10: 3.5, 30: 2.4, 60: 2.05, 120: 1.75, 300: 1.52, 600: 1.36, 1200: 1.28, 1800: 1.22,
                3600: 1.12,
            ]
            for (duration, factor) in bests where Double(duration) <= activity.duration {
                json["maxAvgPower_\(duration)"] = (power * factor).rounded()
            }
        }
        json["aerobicTrainingEffect"] = min(activity.duration / 1500, 4.6)
        json["anaerobicTrainingEffect"] = activity.sport == .ride ? 1.8 : 0.4
        json["trainingEffectLabel"] = activity.name.contains("tempo") ? "TEMPO" : "AEROBIC_BASE"
        json.merge(technique(activity)) { $1 }
        if let speed = activity.averageSpeed {
            let splits: [Int: Double] =
                switch activity.sport {
                case .run: [1000: 0.88, 5000: 0.94, 10_000: 0.97, 21_098: 0.99]
                case .swim: [100: 0.86, 400: 0.93, 1000: 0.97, 1500: 0.98]
                default: [:]
                }
            for (metres, factor) in splits where Double(metres) <= activity.distance {
                json["fastestSplit_\(metres)"] = Double(metres) / speed * factor
            }
        }
        return json
    }
}
