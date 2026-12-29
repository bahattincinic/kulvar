import Foundation
import KulvarModel
import KulvarStats
import MCP

/// How things are written for the model: English names with the unit in them, and nothing where nothing is known.
enum Facts {
    static func object(_ fields: KeyValuePairs<String, Value?>) -> Value {
        .object(Dictionary(fields.compactMap { name, value in value.map { (name, $0) } }) { $1 })
    }

    static func number(_ value: Double?, digits: Int = 0) -> Value? {
        guard let value, value.isFinite else { return nil }
        let scale = pow(10, Double(digits))
        let rounded = (value * scale).rounded() / scale
        return digits == 0 ? .int(Int(rounded)) : .double(rounded)
    }

    static func day(_ date: Date) -> Value {
        .string(date.formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()))
    }

    static func time(_ date: Date) -> Value {
        .string(
            date.formatted(
                Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateTimeSeparator(.space)
                    .time(includingFractionalSeconds: false)))
    }

    static func activity(_ activity: Activity, load: TrainingLoad) -> Value {
        let speed = activity.averageSpeed ?? (activity.duration > 0 ? activity.distance / activity.duration : 0)
        return object([
            "id": .int(Int(activity.id)), "name": .string(activity.name), "sport": .string(activity.sport.rawValue),
            "garmin_type": .string(activity.typeKey), "local_start": time(activity.localStart),
            "place": activity.locationName.map { .string($0) },
            "duration_s": number(activity.duration), "moving_s": number(activity.movingDuration),
            "distance_km": activity.distance > 0 ? number(activity.distance / 1000, digits: 2) : nil,
            "climb_m": activity.elevationGain > 0 ? number(activity.elevationGain) : nil,
            "speed_kmh": speed > 0 && activity.sport == .ride ? number(speed * 3.6, digits: 1) : nil,
            "pace_per_km": speed > 0 && [.run, .walk].contains(activity.sport) ? .string(Words.clock(1000 / speed)) : nil,
            "pace_per_100m": speed > 0 && activity.sport == .swim ? .string(Words.clock(100 / speed)) : nil,
            "average_hr": number(activity.averageHeartRate), "max_hr": number(activity.maxHeartRate),
            "average_power_w": number(activity.averagePower), "normalized_power_w": number(activity.normalizedPower),
            "calories": number(activity.calories), "vo2max": number(activity.vo2Max, digits: 1),
            "training_load": number(load.values[activity.id]),
            "training_load_is_estimated": load.estimated.contains(activity.id) ? true : nil,
            "hr_zone_s": zones(activity.heartRateZoneSeconds), "power_zone_s": zones(activity.powerZoneSeconds),
        ])
    }

    static func totals(_ totals: Totals) -> Value {
        object([
            "sessions": .int(totals.count), "duration_s": number(totals.duration),
            "distance_km": number(totals.distance / 1000, digits: 1), "climb_m": number(totals.elevation),
        ])
    }

    /// Seconds in each zone, zone 1 first.
    static func zones(_ seconds: [Double]) -> Value? {
        seconds.contains { $0 > 0 } ? .array(seconds.map { .int(Int($0)) }) : nil
    }

    static func sumZones(_ activities: [Activity]) -> [Double] {
        activities.reduce(into: [Double](repeating: 0, count: 5)) { sum, activity in
            for (zone, seconds) in activity.heartRateZoneSeconds.prefix(5).enumerated() { sum[zone] += seconds }
        }
    }

    static func form(_ day: Fitness.Day) -> Value {
        object([
            "date": Self.day(day.date), "load": number(day.load), "fitness": number(day.fitness, digits: 1),
            "fatigue": number(day.fatigue, digits: 1), "form": number(day.form, digits: 1),
        ])
    }

    static func name(_ kind: RecordKind) -> String {
        switch kind.measure {
        case .time(let metres): "fastest_\(metres)m_s"
        case .power(let seconds): "best_\(seconds)s_power_w"
        case .distance: "longest_distance_m"
        case .duration: "longest_duration_s"
        case .climb: "most_climb_m"
        }
    }
}
