import Foundation
import KulvarModel

/// One number for how hard each session was. Garmin sends it only for newer activities, so the rest are estimated on
/// the same scale.
public struct TrainingLoad: Sendable {
    public private(set) var values: [Int64: Double] = [:]
    /// Activities whose load was worked out here.
    public private(set) var estimated: Set<Int64> = []

    /// What an hour and a zone-weighted minute are worth before the athlete's own data says otherwise.
    private static let defaultPerHour = 50.0
    private static let defaultPerZoneMinute = 0.6

    public init(_ activities: [Activity]) {
        let known = activities.filter { ($0.trainingLoad ?? 0) > 0 }
        let perZoneMinute = Scale(known) { Self.zoneMinutes($0) }
        let perHour = Scale(known) { $0.duration / 3600 }
        for activity in activities {
            if let load = activity.trainingLoad, load > 0 {
                values[activity.id] = load
                continue
            }
            estimated.insert(activity.id)
            let minutes = Self.zoneMinutes(activity)
            values[activity.id] =
                minutes > 0
                ? minutes * (perZoneMinute.value(for: activity.sport) ?? Self.defaultPerZoneMinute)
                : activity.duration / 3600 * (perHour.value(for: activity.sport) ?? Self.defaultPerHour)
        }
    }

    /// Edwards' method: a minute in zone 5 counts five times as much as one in zone 1.
    static func zoneMinutes(_ activity: Activity) -> Double {
        activity.heartRateZoneSeconds.enumerated().reduce(0) { $0 + Double($1.offset + 1) * $1.element / 60 }
    }

    /// The typical load per unit of effort, by sport where there is enough to go by.
    private struct Scale {
        private var bySport: [Sport: Double] = [:]
        private var overall: Double?

        init(_ activities: [Activity], effort: (Activity) -> Double) {
            let ratios = activities.compactMap { activity -> (Sport, Double)? in
                let effort = effort(activity)
                return effort > 0 ? (activity.sport, activity.trainingLoad! / effort) : nil
            }
            overall = Self.median(ratios.map(\.1))
            for (sport, group) in Dictionary(grouping: ratios, by: \.0) where group.count >= 5 {
                bySport[sport] = Self.median(group.map(\.1))
            }
        }

        func value(for sport: Sport) -> Double? { bySport[sport] ?? overall }

        private static func median(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.sorted()[values.count / 2]
        }
    }
}

/// Fitness, fatigue and form after Banister: load averaged over six weeks, over one week, and the gap between them.
public enum Fitness {
    public struct Day: Identifiable, Equatable, Sendable {
        public var date: Date
        public var load: Double
        /// The slow average. It takes weeks to build and to lose.
        public var fitness: Double
        /// The fast average. It rises and falls within days.
        public var fatigue: Double
        /// Fitness minus fatigue as the day began, before that day's session.
        public var form: Double
        public var id: Date { date }
    }

    public enum State: Sendable { case overreaching, building, steady, fresh, detraining }

    /// One entry per day from the first activity to today.
    public static func days(_ activities: [Activity], load: TrainingLoad, now: Date) -> [Day] {
        let calendar = Calendar.training
        guard let first = activities.map(\.localStart).min() else { return [] }
        let start = calendar.startOfDay(for: first)
        let count = calendar.dateComponents([.day], from: start, to: now).day! + 1
        guard count > 0 else { return [] }
        var loads = [Double](repeating: 0, count: count)
        for activity in activities {
            // Training time is UTC, where every day has the same length.
            let day = Int(activity.localStart.timeIntervalSince(start) / 86_400)
            if loads.indices.contains(day) { loads[day] += load.values[activity.id] ?? 0 }
        }
        var day = Day(date: start.addingTimeInterval(-86_400), load: 0, fitness: 0, fatigue: 0, form: 0)
        return loads.map { load in
            day = next(day, load: load)
            return day
        }
    }

    static func next(_ day: Day, load: Double) -> Day {
        Day(
            date: day.date.addingTimeInterval(86_400), load: load,
            fitness: day.fitness + (load - day.fitness) * (1 - exp(-1 / 42.0)),
            fatigue: day.fatigue + (load - day.fatigue) * (1 - exp(-1 / 7.0)), form: day.fitness - day.fatigue)
    }

    /// What form means depends on how much someone trains, so it is judged against their fitness.
    public static func state(_ day: Day) -> State {
        guard day.fitness > 1 else { return .steady }
        switch day.form / day.fitness {
        case ..<(-0.3): return .overreaching
        case ..<(-0.1): return .building
        case ..<0.05: return .steady
        case ..<0.3: return .fresh
        default: return .detraining
        }
    }
}
