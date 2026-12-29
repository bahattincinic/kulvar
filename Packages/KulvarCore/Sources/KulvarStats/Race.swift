import Foundation
import KulvarModel

/// A race or another day to train for.
public struct Race: Identifiable, Hashable, Codable, Sendable {
    /// In the order they are offered, sport by sport. The names are saved, so they must not change.
    public enum Kind: String, CaseIterable, Identifiable, Codable, Sendable {
        case fiveK, tenK, halfMarathon, marathon, ultra, trailRun, otherRun
        case roadRace, granFondo, timeTrial, gravel, mountainBike, otherRide
        case sprintTriathlon, olympicTriathlon, halfTriathlon, fullTriathlon, duathlon, aquathlon, otherMultisport
        case openWater, poolSwim
        case other

        public var id: String { rawValue }

        public var sport: Sport {
            switch self {
            case .fiveK, .tenK, .halfMarathon, .marathon, .ultra, .trailRun, .otherRun: .run
            case .roadRace, .granFondo, .timeTrial, .gravel, .mountainBike, .otherRide: .ride
            case .sprintTriathlon, .olympicTriathlon, .halfTriathlon, .fullTriathlon, .duathlon, .aquathlon,
                .otherMultisport:
                .multisport
            case .openWater, .poolSwim: .swim
            case .other: .other
            }
        }
    }

    public var id: UUID
    public var title: String
    /// The start of the day, in the `localStart` convention.
    public private(set) var day: Date
    public var kind: Kind
    public var note: String
    /// What the person wants from the day, in their own words.
    public var goals: [String]

    public init(id: UUID = UUID(), title: String, on date: Date, kind: Kind, note: String = "", goals: [String] = []) {
        self.id = id
        self.title = title
        self.kind = kind
        self.note = note
        self.goals = goals
        day = Calendar.training.startOfDay(for: date)
    }

    public var sport: Sport { kind.sport }

    /// Zero on the day itself, negative afterwards.
    public func daysLeft(now: Date) -> Int {
        Calendar.training.dateComponents([.day], from: Calendar.training.startOfDay(for: now), to: day).day ?? 0
    }

    /// The recording of the race: the longest activity in its sport that day, or in any sport for other events.
    public func result(in activities: [Activity]) -> Activity? {
        activities
            .filter { ($0.sport == sport || kind == .other) && Calendar.training.startOfDay(for: $0.localStart) == day }
            .max { $0.duration < $1.duration }
    }
}

extension [Race] {
    /// Today's and later, the nearest first.
    public func upcoming(now: Date) -> [Race] { filter { $0.daysLeft(now: now) >= 0 }.sorted { $0.day < $1.day } }

    /// The latest first.
    public func past(now: Date) -> [Race] { filter { $0.daysLeft(now: now) < 0 }.sorted { $0.day > $1.day } }
}
