import Foundation
import KulvarModel

/// What a person adds to their training by hand: a note, the gear, whether it was a race.
///
/// Activities are deleted when the source of the training changes, and come back under other numbers. An entry
/// remembers when its activity began, so it finds it again.
public struct Journal: Equatable, Sendable {
    public enum GearChoice: Hashable, Codable, Sendable {
        /// Whatever the sport's gear was that day.
        case automatic
        case none
        case gear(Gear.ID)
    }

    public struct Entry: Hashable, Codable, Sendable {
        public var activity: Int64
        public var start: Date
        public var note = ""
        public var gear = GearChoice.automatic
        /// Nil leaves it to the source and the races of the plan.
        public var isRace: Bool?

        public init(_ activity: Activity) {
            self.activity = activity.id
            start = activity.start
        }

        /// Watches and services round the start differently.
        public func isNear(_ start: Date) -> Bool { Journal.isSameStart(self.start, start) }

        fileprivate var isEmpty: Bool { note.isEmpty && gear == .automatic && isRace == nil }
    }

    /// In the order it was added.
    public private(set) var gear: [Gear] = []
    public private(set) var defaults: [GearDefault] = []
    private var entries: [Int64: Entry] = [:]

    public init() {}

    // MARK: - Entries

    /// Watches and services round differently, so a little apart is still the same workout.
    static func isSameStart(_ one: Date, _ other: Date) -> Bool { abs(one.timeIntervalSince(other)) < 90 }

    public func entry(_ activity: Activity) -> Entry { entries[activity.id] ?? Entry(activity) }
    public func note(_ activity: Activity) -> String { entries[activity.id]?.note ?? "" }

    public mutating func save(_ entry: Entry) { entries[entry.activity] = entry.isEmpty ? nil : entry }

    public var allEntries: [Entry] { entries.values.sorted { $0.start < $1.start } }

    /// The entry of the activity that began at a time, whatever number it has here.
    public func entry(activity: Int64, start: Date) -> Entry? {
        entries[activity]
            ?? entries.values.filter { $0.isNear(start) }.min {
                abs($0.start.timeIntervalSince(start)) < abs($1.start.timeIntervalSince(start))
            }
    }

    /// Gives entries whose activity is gone to the one that began at the same time. Says whether any moved.
    public mutating func follow(_ activities: [Activity]) -> Bool {
        guard !entries.isEmpty else { return false }
        let known = Set(activities.map(\.id))
        let lost = entries.values.filter { !known.contains($0.activity) }
        guard !lost.isEmpty else { return false }
        var hasMoved = false
        for var entry in lost {
            let near = activities.filter { entry.isNear($0.start) && entries[$0.id] == nil }
            guard
                let match = near.min(by: {
                    abs($0.start.timeIntervalSince(entry.start)) < abs($1.start.timeIntervalSince(entry.start))
                })
            else { continue }
            entries[entry.activity] = nil
            entry.activity = match.id
            entry.start = match.start
            entries[match.id] = entry
            hasMoved = true
        }
        return hasMoved
    }

    // MARK: - Gear

    public subscript(id: Gear.ID) -> Gear? { gear.first { $0.id == id } }

    /// Adds gear, or replaces the one with the same ID.
    public mutating func save(_ item: Gear) {
        if let index = gear.firstIndex(where: { $0.id == item.id }) { gear[index] = item } else { gear.append(item) }
    }

    /// Takes the gear out, and off every activity it was on.
    public mutating func remove(_ id: Gear.ID) {
        gear.removeAll { $0.id == id }
        defaults.removeAll { $0.gear == id }
        for (key, entry) in entries where entry.gear == .gear(id) {
            var entry = entry
            entry.gear = .automatic
            entries[key] = entry.isEmpty ? nil : entry
        }
    }

    /// Puts gear out of use. From today its sports are without gear, until something else is chosen for them.
    public mutating func retire(_ id: Gear.ID, now: Date) {
        guard var item = self[id] else { return }
        item.isRetired = true
        save(item)
        for sport in sports(of: id) { setDefault(nil, for: sport, from: now) }
    }

    /// Makes this the sport's gear from a day on. Nil leaves the sport without.
    public mutating func setDefault(_ id: Gear.ID?, for sport: Sport, from day: Date) {
        let day = Calendar.training.startOfDay(for: day)
        defaults.removeAll { $0.sport == sport && $0.from >= day }
        // Nothing to end where nothing began.
        guard id != nil || current(sport) != nil else { return }
        defaults.append(GearDefault(sport: sport, from: day, gear: id))
    }

    /// Puts a default in as it was elsewhere, in the place of one from the same day.
    public mutating func restore(_ item: GearDefault) {
        removeDefault(item.sport, from: item.from)
        defaults.append(item)
    }

    public mutating func removeDefault(_ sport: Sport, from day: Date) {
        defaults.removeAll { $0.sport == sport && $0.from == day }
    }

    private func current(_ sport: Sport) -> Gear.ID? { latest(sport)?.gear }

    /// The day a sport's present gear took over.
    public func latest(_ sport: Sport) -> GearDefault? {
        defaults.filter { $0.sport == sport }.max { $0.from < $1.from }
    }

    /// The sports this is the present gear of.
    public func sports(of id: Gear.ID) -> [Sport] { Sport.allCases.filter { current($0) == id } }

    public func gear(for activity: Activity) -> Gear? {
        switch entries[activity.id]?.gear ?? .automatic {
        case .none: nil
        case .gear(let id): self[id]
        case .automatic:
            defaults.filter { $0.sport == activity.sport && $0.from <= activity.localStart }
                .max { $0.from < $1.from }?.gear.flatMap { self[$0] }
        }
    }

    /// Every piece of gear with what was done with it. One pass over the activities.
    public func use(_ activities: [Activity]) -> [GearUse] {
        let used = Dictionary(grouping: gear.isEmpty ? [] : activities) { gear(for: $0)?.id }
        return gear.map { GearUse(gear: $0, activities: used[$0.id] ?? []) }
    }
}

extension Journal: Codable {
    private enum Key: String, CodingKey { case gear, defaults, entries }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        gear = try values.decodeIfPresent([Gear].self, forKey: .gear) ?? []
        defaults = try values.decodeIfPresent([GearDefault].self, forKey: .defaults) ?? []
        let list = try values.decodeIfPresent([Entry].self, forKey: .entries) ?? []
        entries = Dictionary(list.map { ($0.activity, $0) }) { first, _ in first }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: Key.self)
        try values.encode(gear, forKey: .gear)
        try values.encode(defaults, forKey: .defaults)
        try values.encode(entries.values.sorted { $0.start < $1.start }, forKey: .entries)
    }
}
