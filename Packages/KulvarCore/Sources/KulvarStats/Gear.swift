import Foundation
import KulvarModel

/// Shoes, a bike or something else that wears with use.
public struct Gear: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, CaseIterable, Identifiable, Codable, Sendable {
        case shoes, bike, other

        public var id: String { rawValue }

        /// The sports it is usually for. Any other sport can still be given it by hand.
        public var sports: [Sport] {
            switch self {
            case .shoes: [.run, .walk, .strength]
            case .bike: [.ride]
            case .other: Sport.allCases
            }
        }
    }

    public var id: UUID
    public var kind: Kind
    /// What the person calls it. May be empty.
    public var name: String
    public var brand: String
    public var model: String
    public var note: String
    /// Metres it had behind it before Kulvar counted.
    public var startDistance: Double
    /// Metres after which it is worth replacing or servicing.
    public var limit: Double?
    /// No longer in use. What was done with it stays.
    public var isRetired: Bool

    public init(
        id: UUID = UUID(), kind: Kind, name: String = "", brand: String = "", model: String = "", note: String = "",
        startDistance: Double = 0, limit: Double? = nil, isRetired: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.brand = brand
        self.model = model
        self.note = note
        self.startDistance = startDistance
        self.limit = limit
        self.isRetired = isRetired
    }

    /// Brand and model, as on the box.
    public var product: String { [brand, model].filter { !$0.isEmpty }.joined(separator: " ") }
    public var title: String { name.isEmpty ? product : name }
}

/// From a day on, everything in a sport is done with this gear, until a later one takes over.
public struct GearDefault: Hashable, Codable, Sendable {
    public var sport: Sport
    /// The start of the day, in the `localStart` convention.
    public var from: Date
    /// Nil where the sport is without gear again.
    public var gear: Gear.ID?
}

/// How much a piece of gear was used.
public struct GearUse: Equatable, Sendable {
    public var gear: Gear
    /// Newest first.
    public var activities: [Activity]
    public var totals: Totals

    init(gear: Gear, activities: [Activity]) {
        self.gear = gear
        self.activities = activities
        totals = Totals(activities)
    }

    /// With what it had behind it before.
    public var distance: Double { gear.startDistance + totals.distance }
    /// Above 1 once it is over its limit.
    public var share: Double? { gear.limit.flatMap { $0 > 0 ? distance / $0 : nil } }
}
