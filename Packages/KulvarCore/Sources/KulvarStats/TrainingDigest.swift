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

    // What came later is optional, so that a file written before still opens.

    /// Form at the start of each of the last six weeks' days, up to `load.day`.
    public var formHistory: [Double]?
    /// The four weeks before the digest was made. The activities in it have no zones.
    public var intensity: Intensity?
    /// The Monday the current row of weeks began, which can be before the first activity in here.
    public var streakStart: Date?
    public var longestStreak: Int?
    /// Only on an iPhone, for its watch, and only when they are turned on.
    public var recovery: [Reading]?
    public var weight: Weight?

    /// A measure of a day against what is usual.
    public struct Reading: Codable, Equatable, Sendable, Identifiable {
        public var measure: RecoveryMeasure
        public var day: Date
        public var value: Double
        public var usual: Double?
        public var standing: Recovery.Standing?
        public var id: RecoveryMeasure { measure }
    }

    public struct Weight: Codable, Equatable, Sendable {
        /// The average of a week.
        public var current: Double
        public var target: Double?
        /// How much of the way is done, from 0 to 1.
        public var share: Double?
        public var left: Double?
        /// Kilograms a week.
        public var pace: Double?
    }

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
        let days = Fitness.days(activities, load: TrainingLoad(activities), now: now)
        load = days.last.map { Load(day: $0.date, fitness: $0.fitness, fatigue: $0.fatigue, form: $0.form) }
        formHistory = days.suffix(42).map { ($0.form * 10).rounded() / 10 }
        let intensity = Intensity(activities, in: Intensity.fourWeeks(until: now))
        self.intensity = intensity.total > 0 ? intensity : nil
        let rhythm = TrainingRhythm(activities, now: now)
        longestStreak = rhythm.longest
        streakStart = rhythm.streakStart
    }

    /// Form today, counting the days since the digest was made as rest.
    public func form(now: Date) -> Fitness.Day? {
        guard let load else { return nil }
        var day = Fitness.Day(date: load.day, load: 0, fitness: load.fitness, fatigue: load.fatigue, form: load.form)
        let today = Calendar.training.startOfDay(for: now)
        while day.date < today { day = Fitness.next(day, load: 0) }
        return day
    }

    /// Adds what an iPhone may tell its own watch about the body.
    public mutating func add(days: [DailyHealth], weights: WeightTrend?, goal: WeightGoal?, now: Date) {
        let recovery = Recovery(days, now: now)
        let readings = recovery.measures.compactMap { measure in
            recovery.latest(measure).map {
                Reading(measure: measure, day: $0.day, value: $0.value, usual: $0.usual, standing: $0.standing)
            }
        }
        self.recovery = readings.isEmpty ? nil : readings
        weight = weights?.current.map { current in
            let progress = goal.flatMap { weights?.progress($0, now: now) }
            return Weight(current: current, target: goal?.target, share: progress?.share, left: progress?.left, pace: weights?.pace(now: now))
        }
    }

    /// Weeks in a row with training. The activities reach back two years at most, the row can be older.
    public func rhythm(now: Date) -> (streak: Int, longest: Int, weeks: [TrainingRhythm.Week], average: Double?) {
        let rhythm = TrainingRhythm(activities, last: 8, now: now)
        var streak = rhythm.streak
        if streak > 0, let streakStart, let start = rhythm.streakStart, streakStart < start,
            let first = activities.map(\.localStart).min(), start <= Period(.week, containing: first).start
        {
            streak += Int((start.timeIntervalSince(streakStart) / (7 * 86_400)).rounded())
        }
        return (streak, max(streak, longestStreak ?? 0), rhythm.weeks, rhythm.average)
    }

    /// What was measured lately. Older readings say nothing about today.
    public func recovery(now: Date) -> [Reading] {
        let first = Calendar.training.startOfDay(for: now).addingTimeInterval(-3 * 86_400)
        return (recovery ?? []).filter { $0.day >= first }
    }

    /// Form after that many days of rest from today.
    public func form(afterRest days: Int, now: Date) -> Fitness.Day? { form(now: now.addingTimeInterval(Double(days) * 86_400)) }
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
