import Foundation
import KulvarModel

/// Sums and series over a set of activities. Pure functions: filter by sport before calling.
public enum TrainingStats {
    public struct Bucket: Identifiable, Equatable, Sendable {
        public var period: Period
        public var sport: Sport
        public var totals: Totals
        public var id: String { "\(period.start.timeIntervalSince1970)-\(sport.rawValue)" }
    }

    /// Totals per period and sport for the last `count` periods, oldest first.
    public static func volume(
        _ activities: [Activity], by granularity: Granularity, last count: Int, now: Date
    ) -> (periods: [Period], buckets: [Bucket]) {
        let current = Period(granularity, containing: now)
        let periods = (0..<count).reversed().map { current.shifted(by: -$0) }
        let first = periods.first?.start ?? now
        var totals: [Period: [Sport: Totals]] = [:]
        for activity in activities where activity.localStart >= first && activity.localStart < current.interval.end {
            totals[Period(granularity, containing: activity.localStart), default: [:]][
                activity.sport, default: Totals()
            ].add(activity)
        }
        let buckets = periods.flatMap { period in
            Sport.allCases.compactMap { sport in
                totals[period]?[sport].map { Bucket(period: period, sport: sport, totals: $0) }
            }
        }
        return (periods, buckets)
    }

    public static func totals(_ activities: [Activity], in interval: DateInterval) -> Totals {
        Totals(activities.lazy.filter { $0.localStart >= interval.start && $0.localStart < interval.end })
    }

    public struct Comparison: Equatable, Sendable {
        public var current: Totals
        public var previous: Totals

        /// Relative change, or nil when there is nothing to compare with.
        public func change(_ metric: Metric) -> Double? {
            previous[metric] > 0 ? current[metric] / previous[metric] - 1 : nil
        }
    }

    /// Two periods side by side. When one is still running, the other is cut to the same number of days.
    public static func compare(
        _ activities: [Activity], _ current: Period, with previous: Period, now: Date
    ) -> Comparison {
        Comparison(
            current: totals(activities, in: current.elapsed(like: previous, at: now)),
            previous: totals(activities, in: previous.elapsed(like: current, at: now)))
    }

    public struct CumulativePoint: Identifiable, Equatable, Sendable {
        /// Days since the period began, from 0.
        public var day: Int
        public var value: Double
        public var id: Int { day }
    }

    /// The running total for each day of a period, up to today when it is still running.
    public static func cumulative(
        _ activities: [Activity], metric: Metric, in period: Period, now: Date
    ) -> [CumulativePoint] {
        let calendar = Calendar.training
        let end = min(period.interval.end, max(period.start, calendar.startOfDay(for: now) + 86_400))
        let days = calendar.dateComponents([.day], from: period.start, to: end).day!
        guard days > 0 else { return [] }
        var daily = [Double](repeating: 0, count: days)
        for activity in activities where activity.localStart >= period.start && activity.localStart < end {
            let day = calendar.dateComponents([.day], from: period.start, to: activity.localStart).day!
            daily[day] += Totals([activity])[metric]
        }
        var sum = 0.0
        return daily.enumerated().map { day, value in
            sum += value
            return CumulativePoint(day: day, value: sum)
        }
    }

    /// Training seconds per day, for the calendar heat map.
    public static func dailyDuration(_ activities: [Activity]) -> [Date: Double] {
        activities.reduce(into: [:]) {
            $0[Calendar.training.startOfDay(for: $1.localStart), default: 0] += $1.duration
        }
    }
}
