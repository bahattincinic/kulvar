import Foundation

enum PolarSport {
    /// Polar documents an object around the list, and sends the list alone.
    static func names(from data: Data) throws -> [String: String] {
        struct Entry: Decodable {
            var id: PolarID
            var name: String?
        }
        struct Wrapped: Decodable { var sports: [Entry]? }
        let decoder = JSONDecoder()
        let entries = try (try? decoder.decode([Entry].self, from: data)) ?? decoder.decode(Wrapped.self, from: data).sports ?? []
        return Dictionary(entries.compactMap { entry in entry.name.map { (entry.id.value, $0) } }, uniquingKeysWith: { $1 })
    }

    /// In Garmin's words, which the rest of Kulvar sorts sports by.
    static func typeKey(_ name: String?) -> String {
        guard let name = name?.uppercased() else { return "other" }
        switch name {
        case "MOTORCYCLING": return "other"
        case "RUNNING", "ROAD_RUNNING", "JOGGING": return "running"
        case "TREADMILL_RUNNING", "INDOOR_RUNNING": return "treadmill_running"
        case "CYCLING", "ROAD_BIKING", "ROAD_CYCLING": return "cycling"
        case "INDOOR_CYCLING", "SPINNING": return "indoor_cycling"
        case "POOL_SWIMMING", "SWIMMING": return "lap_swimming"
        case "OPEN_WATER_SWIMMING": return "open_water_swimming"
        case "STRENGTH_TRAINING": return "strength_training"
        case "WALKING", "NORDIC_WALKING": return "walking"
        case "HIKING": return "hiking"
        case "TRIATHLON", "DUATHLON", "OFFROADTRIATHLON", "OFFROADDUATHLON", "FREE_MULTISPORT": return "multi_sport"
        default: return name.lowercased()
        }
    }
}

/// Polar's identifiers are numbers in one place, text in another, and often wrapped in an object.
struct PolarID: Decodable, Equatable, Sendable {
    var value: String

    private enum Keys: CodingKey { case id }

    init(from decoder: any Decoder) throws {
        if let box = try? decoder.container(keyedBy: Keys.self), let inner = try? box.decode(PolarID.self, forKey: .id) {
            self = inner
            return
        }
        let single = try decoder.singleValueContainer()
        if let number = try? single.decode(Int64.self) { value = String(number) } else { value = try single.decode(String.self) }
    }
}
