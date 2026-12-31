import Foundation
import KulvarModel

/// A weight someone wants to reach, and where they set out from.
public struct WeightGoal: Codable, Equatable, Sendable {
    public var start: Double
    /// Midnight in training time, like `by`.
    public var startDay: Date
    public var target: Double
    public var by: Date?

    public init(start: Double, startDay: Date, target: Double, by: Date? = nil) {
        self.start = start
        self.startDay = startDay
        self.target = target
        self.by = by
    }

    public var isLoss: Bool { target < start }

    /// Kilograms a week from the first day to the last. Nil without a date.
    public var pace: Double? {
        guard let by else { return nil }
        let weeks = by.timeIntervalSince(startDay) / (7 * 86_400)
        return weeks >= 1 ? (target - start) / weeks : nil
    }

    /// Faster than one percent of the body a week costs strength, and is hard to keep up.
    public var isFast: Bool { pace.map { abs($0) > start * 0.01 } ?? false }
}

/// Weight without its daily ups and downs, which are mostly water.
public struct WeightTrend: Sendable {
    /// One weight per day, oldest first.
    public let weights: [BodyWeight]
    /// The mean of the seven days up to each weight.
    public let means: [BodyWeight]

    /// Weights of earlier lists win over those of later ones on the same day.
    public init(_ lists: [BodyWeight]...) {
        var byDay: [Date: BodyWeight] = [:]
        for list in lists {
            for weight in list where byDay[weight.day] == nil && BodyWeight.plausible.contains(weight.kilograms) {
                byDay[weight.day] = weight
            }
        }
        let weights = byDay.values.sorted { $0.day < $1.day }
        self.weights = weights
        means = weights.indices.map { index in
            let first = weights[index].day.addingTimeInterval(-6 * 86_400)
            let week = weights[...index].reversed().prefix { $0.day >= first }
            return BodyWeight(day: weights[index].day, kilograms: week.reduce(0) { $0 + $1.kilograms } / Double(week.count))
        }
    }

    public var latest: BodyWeight? { weights.last }
    /// What the week around the newest weight says. This is the figure to go by.
    public var current: Double? { means.last?.kilograms }

    /// Kilograms a week over the last four weeks, as a straight line through the weights. Nil when they are too few or
    /// too close together to mean anything.
    public func pace(now: Date) -> Double? {
        let first = now.addingTimeInterval(-28 * 86_400)
        let recent = weights.filter { $0.day >= first && $0.day <= now }
        guard recent.count >= 4, let start = recent.first?.day, let end = recent.last?.day, end.timeIntervalSince(start) >= 10 * 86_400
        else { return nil }
        let points = recent.map { ($0.day.timeIntervalSince(start) / (7 * 86_400), $0.kilograms) }
        let count = Double(points.count)
        let (x, y) = (points.reduce(0) { $0 + $1.0 } / count, points.reduce(0) { $0 + $1.1 } / count)
        let spread = points.reduce(0) { $0 + ($1.0 - x) * ($1.0 - x) }
        return spread > 0 ? points.reduce(0) { $0 + ($1.0 - x) * ($1.1 - y) } / spread : nil
    }

    public struct Progress: Equatable, Sendable {
        /// From 0 at the start to 1 at the target.
        public var share: Double
        /// Kilograms still to go, never negative.
        public var left: Double
        public var isReached: Bool
        /// Where an even pace would be by now, as a share. Nil without a date.
        public var expected: Double?
        /// When the target comes at the pace of the last four weeks. Nil when it moves away or hardly moves.
        public var arrival: Date?
    }

    public func progress(_ goal: WeightGoal, now: Date) -> Progress? {
        guard let current else { return nil }
        let way = goal.target - goal.start
        let isReached = goal.isLoss ? current <= goal.target : current >= goal.target
        let share = way == 0 ? 1 : min(max((current - goal.start) / way, 0), 1)
        var expected: Double?
        if let by = goal.by, by > goal.startDay {
            expected = min(max(now.timeIntervalSince(goal.startDay) / by.timeIntervalSince(goal.startDay), 0), 1)
        }
        var arrival: Date?
        let left = abs(goal.target - current)
        if !isReached, let pace = pace(now: now), pace * way > 0, abs(pace) >= 0.05 {
            let weeks = left / abs(pace)
            // Nobody can say anything about what comes after two years.
            if weeks < 104 { arrival = Calendar.training.startOfDay(for: now.addingTimeInterval(weeks * 7 * 86_400)) }
        }
        return Progress(share: isReached ? 1 : share, left: isReached ? 0 : left, isReached: isReached, expected: expected, arrival: arrival)
    }
}
