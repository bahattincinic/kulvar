import Foundation
import KulvarModel

/// What the widgets need, small enough to read in a moment. It can be drawn days later: the current week, and a form
/// that keeps falling without training, are worked out when they are shown.
public struct TrainingDigest: Codable, Equatable, Sendable {
    /// Since the start of last year, without names and places.
    public var activities: [Activity]
    public var goals: [Goal]
    /// Those still to come, without notes and goals.
    public var races: [Race]
    /// Where form stood at the end of `day`. Nil without any activity.
    public var load: Load?
    /// When Garmin was last asked.
    public var updated: Date?
    /// The language the app was showing.
    public var language: String

    public struct Load: Codable, Equatable, Sendable {
        public var day: Date
        public var fitness: Double
        public var fatigue: Double
        /// As `day` began.
        public var form: Double
    }

    public init(activities: [Activity], goals: [Goal], races: [Race] = [], updated: Date?, language: String, now: Date) {
        let start = Period(.year, containing: now).shifted(by: -1).start
        self.activities = activities.filter { $0.localStart >= start }.map { activity in
            var activity = activity
            activity.name = ""
            activity.locationName = nil
            activity.isRace = nil
            activity.heartRateZoneSeconds = []
            activity.powerZoneSeconds = []
            return activity
        }
        self.goals = goals
        self.races = races.upcoming(now: now).map { Race(id: $0.id, title: $0.title, on: $0.day, kind: $0.kind) }
        self.updated = updated
        self.language = language
        load = Fitness.days(activities, load: TrainingLoad(activities), now: now).last.map {
            Load(day: $0.date, fitness: $0.fitness, fatigue: $0.fatigue, form: $0.form)
        }
    }

    /// Form today, counting the days since the digest was made as rest.
    public func form(now: Date) -> Fitness.Day? {
        guard let load else { return nil }
        var day = Fitness.Day(date: load.day, load: 0, fitness: load.fitness, fatigue: load.fatigue, form: load.form)
        let today = Calendar.training.startOfDay(for: now)
        while day.date < today { day = Fitness.next(day, load: 0) }
        return day
    }
}

extension TrainingDigest {
    /// Squeezed for the way to a watch, which takes no more than about 260 kB at a time.
    public func packed() throws -> Data {
        try (JSONEncoder().encode(self) as NSData).compressed(using: .lzma) as Data
    }

    public init(packed data: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: (data as NSData).decompressed(using: .lzma) as Data)
    }
}
