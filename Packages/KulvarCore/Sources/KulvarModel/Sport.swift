/// The sport families Kulvar groups by.
public enum Sport: String, CaseIterable, Codable, Sendable, Identifiable {
    case run, ride, swim, strength, multisport, walk, yoga, pilates, dance, other

    public var id: String { rawValue }

    /// A sport that only a newer version knows must not make a whole list, backup or widget unreadable.
    public init(from decoder: any Decoder) throws {
        self = Sport(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
    }

    /// Folds the finer kinds of training, such as `trail_running`, into the families. The words are Garmin's, which are
    /// the finest of any source. The others translate theirs.
    public init(typeKey key: String) {
        switch key {
        case let key where key.contains("running"): self = .run
        case let key
        where key.contains("cycling") || key.contains("biking") || key.contains("ride")
            || key.contains("bmx") || key.contains("cyclocross"):
            self = .ride
        case let key where key.contains("swimming"): self = .swim
        case "strength_training": self = .strength
        case "multi_sport": self = .multisport
        case "walking", "hiking", "casual_walking", "speed_walking": self = .walk
        case let key where key.contains("yoga"): self = .yoga
        case let key where key.contains("pilates"): self = .pilates
        case let key where key.contains("danc") || key.contains("ballet"): self = .dance
        default: self = .other
        }
    }
}
