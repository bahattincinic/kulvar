import Foundation
import KulvarHealth
import KulvarModel

/// A training session as Polar lists it. Only what Kulvar shows is read. Polar leaves out whatever is zero, so
/// nearly everything can be missing.
public struct PolarSession: Decodable, Sendable {
    var identifier: PolarID
    /// Changes with every edit.
    public var modified: String?
    var startTime: String
    var durationMillis: Double?
    var name: String?
    var distanceMeters: Double?
    var calories: Double?
    var hrAvg: Double?
    var hrMax: Double?
    var timezoneOffsetMinutes: Double?
    var sport: PolarID?
    var exercises: [Exercise]?
    var trainingLoadReport: LoadReport?

    struct Exercise: Decodable, Sendable {
        var startTime: String?
        var ascentMeters: Double?
        var sport: PolarID?
        var samples: Samples?
        var routes: Routes?
        var laps: Laps?
        var zones: [Zones]?
        var statistics: Statistics?
        var trainingLoadReport: LoadReport?
    }

    struct LoadReport: Decodable, Sendable { var cardioLoad: Double? }

    struct Samples: Decodable, Sendable {
        struct Series: Decodable, Sendable {
            var type: String?
            var intervalMillis: Double?
            var values: [Value]?
        }
        var samples: [Series]?
        var swimmingPhases: Phases?
    }

    /// A gap in the readings comes as the text "NaN".
    struct Value: Decodable, Sendable {
        var number: Double?
        init(from decoder: any Decoder) throws {
            number = (try? decoder.singleValueContainer().decode(Double.self)).flatMap { $0.isFinite ? $0 : nil }
        }
    }

    struct Phases: Decodable, Sendable {
        struct Phase: Decodable, Sendable {
            var startOffsetMillis: Double?
            var durationMillis: Double?
            var style: String?
            var strokes: Int?
        }
        var startTime: String?
        var phases: [Phase]?
    }

    struct Routes: Decodable, Sendable {
        struct Route: Decodable, Sendable {
            var startTime: String?
            var wayPoints: [Point]?
        }
        struct Point: Decodable, Sendable {
            var latitude: Double?
            var longitude: Double?
            var altitude: Double?
            var elapsedMillis: Double?
        }
        var route: Route?
    }

    struct Laps: Decodable, Sendable {
        struct Lap: Decodable, Sendable {
            var splitTimeMillis: Double?
            var durationMillis: Double?
            var distanceMeters: Double?
            var ascentMeters: Double?
            var statistics: Statistics?
        }
        var laps: [Lap]?
        var autoLaps: [Lap]?
    }

    struct Statistics: Decodable, Sendable {
        struct Entry: Decodable, Sendable {
            var type: String?
            var avg: Double?
        }
        var statistics: [Entry]?

        func average(_ type: String) -> Double? { statistics?.first { $0.type == "STATISTICS_TYPE_\(type)" }?.avg }
    }

    struct Zones: Decodable, Sendable {
        struct Zone: Decodable, Sendable {
            var lowerLimit: Double?
            var inZone: Double?
        }
        var type: String?
        var zones: [Zone]?
    }

    static func list(from data: Data) throws -> [PolarSession] {
        struct Answer: Decodable { var trainingSessions: [PolarSession]? }
        return try JSONDecoder().decode(Answer.self, from: data).trainingSessions ?? []
    }

    // MARK: - In Kulvar's terms

    /// Activities are numbered, and Polar's identifiers are text. FNV-1a spreads them over 63 bits.
    public var activityID: Int64 {
        let hash = identifier.value.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        return Int64(hash & UInt64(Int64.max))
    }

    /// The wall-clock start, as `Activity.localStart`.
    public var localStart: Date? { Self.date(startTime) }
    private var offset: TimeInterval { (timezoneOffsetMinutes ?? 0) * 60 }

    /// Nil when Polar's start time cannot be read. `sports` holds the names by number, and `title` names a session
    /// that has no name.
    public func activity(sports: [String: String], title: (_ typeKey: String) -> String) -> Activity? {
        guard let localStart else { return nil }
        let typeKey = typeKey(sports: sports)
        let duration = (durationMillis ?? 0) / 1000
        let distance = distanceMeters ?? 0
        let name = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let exercises = exercises ?? []
        let loads = exercises.compactMap(\.trainingLoadReport?.cardioLoad).filter { $0 > 0 }
        let powers = exercises.compactMap { $0.statistics?.average("POWER") }
        return Activity(
            id: activityID, name: name.isEmpty ? title(typeKey) : name, typeKey: typeKey,
            start: localStart.addingTimeInterval(-offset), localStart: localStart, duration: duration,
            movingDuration: duration, distance: distance,
            elevationGain: exercises.compactMap(\.ascentMeters).reduce(0, +),
            averageSpeed: distance > 0 && duration > 0 ? distance / duration : nil,
            averageHeartRate: hrAvg, maxHeartRate: hrMax, averagePower: powers.count == 1 ? powers[0] : nil,
            calories: calories,
            trainingLoad: trainingLoadReport?.cardioLoad.flatMap { $0 > 0 ? $0 : nil }
                ?? (loads.isEmpty ? nil : loads.reduce(0, +)),
            heartRateZoneSeconds: zoneSeconds("HEART_RATE"), powerZoneSeconds: zoneSeconds("POWER"))
    }

    private func typeKey(sports: [String: String]) -> String {
        let parts = Set((exercises ?? []).compactMap { $0.sport?.value })
        if parts.count > 1 { return "multi_sport" }
        return PolarSport.typeKey((sport?.value ?? parts.first).flatMap { sports[$0] })
    }

    private func zoneSeconds(_ type: String) -> [Double] {
        var total: [Double] = []
        for zones in (exercises ?? []).flatMap({ $0.zones ?? [] }) where zones.type == "ZONE_TYPE_\(type)" {
            let seconds = (zones.zones ?? []).sorted { ($0.lowerLimit ?? 0) < ($1.lowerLimit ?? 0) }.map { ($0.inZone ?? 0) / 1000 }
            if total.count < seconds.count { total += Array(repeating: 0, count: seconds.count - total.count) }
            for (index, value) in seconds.enumerated() { total[index] += value }
        }
        return total.contains { $0 > 0 } ? total : []
    }

    /// Everything measured, on real time. The parts of a triathlon follow each other.
    public var recording: HealthRecording {
        var all = HealthRecording()
        for exercise in exercises ?? [] {
            guard let start = time(exercise.startTime) ?? time(startTime) else { continue }
            all.heartRate += readings("HEART_RATE", in: exercise, from: start).filter { $0.value > 0 }
            all.power += power(of: exercise, from: start)
            let distances = readings("DISTANCE", in: exercise, from: start)
            all.stretches += zip(distances, distances.dropFirst()).compactMap { from, to in
                to.value > from.value ? .init(start: from.time, end: to.time, distance: to.value - from.value) : nil
            }
            if let route = exercise.routes?.route {
                let begin = time(route.startTime) ?? start
                all.places += (route.wayPoints ?? []).compactMap { point in
                    guard point.latitude != nil || point.longitude != nil else { return nil }
                    return .init(
                        time: begin.addingTimeInterval((point.elapsedMillis ?? 0) / 1000), latitude: point.latitude ?? 0,
                        longitude: point.longitude ?? 0, altitude: point.altitude)
                }
            }
            if let phases = exercise.samples?.swimmingPhases {
                let begin = time(phases.startTime) ?? start
                all.lengths += (phases.phases ?? []).filter { !["TURN", "OTHER"].contains($0.style ?? "OTHER") }.map {
                    .init(
                        start: begin.addingTimeInterval(($0.startOffsetMillis ?? 0) / 1000),
                        duration: ($0.durationMillis ?? 0) / 1000, strokes: $0.strokes)
                }
            }
        }
        return all
    }

    /// The recording on one time line, with the laps the person took or, failing those, the watch did.
    public func track(sport: Sport) -> Track? {
        guard var track = recording.track(sport: sport) else { return nil }
        let own = (exercises ?? []).flatMap { exercise -> [Track.Lap] in
            guard let start = time(exercise.startTime) ?? time(startTime), let laps = exercise.laps else { return [] }
            let chosen = laps.laps.flatMap { $0.isEmpty ? nil : $0 } ?? laps.autoLaps ?? []
            return chosen.map { lap in
                let duration = (lap.durationMillis ?? 0) / 1000
                return Track.Lap(
                    // The split is when the lap ended.
                    start: start.addingTimeInterval(max((lap.splitTimeMillis ?? 0) / 1000 - duration, 0)),
                    duration: duration, distance: lap.distanceMeters ?? 0,
                    averageHeartRate: lap.statistics?.average("HEART_RATE"),
                    averagePower: lap.statistics?.average("POWER"), ascent: lap.ascentMeters)
            }
        }
        if own.count > 1 { track.laps = own }
        return track
    }

    private func series(_ type: String, in exercise: Exercise) -> [Samples.Series] {
        (exercise.samples?.samples ?? []).filter { $0.type == type }
    }

    private func readings(_ type: String, in exercise: Exercise, from start: Date) -> [HealthRecording.Reading] {
        guard let series = series(type, in: exercise).first else { return [] }
        let step = (series.intervalMillis ?? 1000) / 1000
        return (series.values ?? []).enumerated().compactMap { index, value in
            value.number.map { .init(time: start.addingTimeInterval(Double(index) * step), value: $0) }
        }
    }

    /// Polar gives each pedal its own readings. Together they are the rider's power.
    private func power(of exercise: Exercise, from start: Date) -> [HealthRecording.Reading] {
        var total: [Date: Double] = [:]
        for side in ["LEFT", "RIGHT"] {
            for reading in readings("\(side)_CRANK_CURRENT_POWER", in: exercise, from: start) where reading.value >= 0 {
                total[reading.time, default: 0] += reading.value
            }
        }
        return total.map { .init(time: $0.key, value: $0.value) }.sorted { $0.time < $1.time }
    }

    private func time(_ local: String?) -> Date? { local.flatMap(Self.date)?.addingTimeInterval(-offset) }

    /// Polar's local times have no zone. They are read as if they were UTC.
    static func date(_ text: String) -> Date? {
        let whole = text.prefix(19)
        guard let date = try? Date(whole + "Z", strategy: .iso8601) else { return nil }
        let fraction = text.dropFirst(19).prefix { $0 == "." || $0.isNumber }
        return date.addingTimeInterval(Double("0" + fraction) ?? 0)
    }
}
