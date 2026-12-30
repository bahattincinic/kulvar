import Foundation
import KulvarModel

/// A week, month or year in the few facts worth telling others.
public struct Recap: Sendable {
    public struct Lane: Identifiable, Equatable, Sendable {
        public var sport: Sport
        public var totals: Totals
        public var id: Sport { sport }
    }

    public var period: Period
    /// With the period before, cut to the same number of days while this one is running.
    public var comparison: TrainingStats.Comparison
    /// The sports trained, the one with the most time first.
    public var lanes: [Lane]
    /// Days with at least one activity.
    public var activeDays: Int
    /// One value for each day of a week or month, and for each month of a year.
    public var bars: [Totals]
    /// The activities that took the most time and went the farthest.
    public var longest: Activity?
    public var farthest: Activity?
    /// The best ever that were set in this period and still stand.
    public var records: [Records.Record]

    /// `records` are the best ever in everything, whatever the period.
    public init(_ activities: [Activity], in period: Period, records: [Records.Record], now: Date) {
        let calendar = Calendar.training
        let inside = activities.filter { period.contains($0.localStart) }
        self.period = period
        comparison = TrainingStats.compare(activities, period, with: period.shifted(by: -1), now: now)
        lanes = Dictionary(grouping: inside, by: \.sport)
            .map { Lane(sport: $0.key, totals: Totals($0.value)) }
            .sorted { ($0.totals.duration, $1.sport.rawValue) > ($1.totals.duration, $0.sport.rawValue) }
        activeDays = Set(inside.map { calendar.startOfDay(for: $0.localStart) }).count
        let unit: Calendar.Component = period.granularity == .year ? .month : .day
        let count = calendar.dateComponents([unit], from: period.start, to: period.interval.end).value(for: unit)!
        var bars = [Totals](repeating: Totals(), count: count)
        for activity in inside {
            bars[calendar.dateComponents([unit], from: period.start, to: activity.localStart).value(for: unit)!].add(activity)
        }
        self.bars = bars
        longest = inside.max { $0.duration < $1.duration }
        farthest = inside.filter { $0.distance > 0 }.max { $0.distance < $1.distance }
        let sports = Set(inside.map(\.sport))
        self.records = records.filter { sports.contains($0.kind.sport) && period.contains($0.best.activity.localStart) }
    }
}

extension TrackProfile {
    /// The route without its beginning and end, so that a map does not show where somebody lives.
    /// Empty when the route never leaves the two circles.
    public func routeWithoutEnds(radius: Double = 300) -> [Point] {
        let route = points.filter { $0.latitude != nil && $0.longitude != nil }
        guard let first = route.first, let last = route.last,
            let start = route.firstIndex(where: { Self.metres(from: first, to: $0) > radius }),
            let end = route.lastIndex(where: { Self.metres(from: last, to: $0) > radius }), start < end
        else { return [] }
        return Array(route[start...end])
    }

    /// Good enough over the few hundred metres it is used for.
    private static func metres(from a: Point, to b: Point) -> Double {
        let degree = 111_195.0
        let north = (b.latitude! - a.latitude!) * degree
        let east = (b.longitude! - a.longitude!) * degree * cos(a.latitude! * .pi / 180)
        return (north * north + east * east).squareRoot()
    }
}
