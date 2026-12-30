/// The sport families Kulvar groups by. Garmin's many type keys are folded into these.
public enum Sport: String, CaseIterable, Codable, Sendable, Identifiable {
    case run, ride, swim, strength, multisport, walk, yoga, pilates, dance, other

    public var id: String { rawValue }

    public init(garminTypeKey key: String) {
        switch key {
        case let key where key.contains("running"): self = .run
        case let key where key.contains("cycling") || key.contains("biking") || key.contains("ride")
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
