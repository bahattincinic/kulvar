import Foundation
import KulvarModel

/// An amount to reach in every week, month or year.
public struct Goal: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var granularity: Granularity
    public var metric: Metric
    /// Nil counts every sport.
    public var sport: Sport?
    /// In the metric's SI unit: metres, seconds or sessions.
    public var target: Double

    public init(id: UUID = UUID(), granularity: Granularity, metric: Metric, sport: Sport? = nil, target: Double) {
        self.id = id
        self.granularity = granularity
        self.metric = metric
        self.sport = sport
        self.target = target
    }
}

/// Where a goal stands in the period that is running.
public struct GoalProgress: Equatable, Sendable {
    public var period: Period
    public var done: Double
    public var target: Double
    /// What an even pace would have reached by now.
    public var expected: Double

    public init(_ goal: Goal, activities: [Activity], now: Date) {
        period = Period(goal.granularity, containing: now)
        let counted = activities.filter { goal.sport == nil || $0.sport == goal.sport }
        done = TrainingStats.totals(counted, in: period.interval)[goal.metric]
        target = goal.target
        expected = goal.target * now.timeIntervalSince(period.start) / period.interval.duration
    }

    public var isReached: Bool { done >= target }
    public var share: Double { target > 0 ? done / target : 0 }
    public var lead: Double { done - expected }
    public var remaining: Double { max(target - done, 0) }
}
