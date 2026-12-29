import Foundation
import KulvarModel

/// One row of the training calendar: seven days from Monday, and what they add up to.
public struct CalendarWeek: Identifiable, Equatable, Sendable {
    public struct Day: Identifiable, Equatable, Sendable {
        public var date: Date
        /// In the order they were done.
        public var activities: [Activity]
        public var id: Date { date }
    }

    public struct SportTotals: Identifiable, Equatable, Sendable {
        public var sport: Sport
        public var totals: Totals
        public var id: Sport { sport }
    }

    public var period: Period
    public var days: [Day]
    public var totals: Totals
    public var sports: [SportTotals]

    public var id: Date { period.start }
    public var isEmpty: Bool { totals.count == 0 }

    /// The last `count` weeks, newest first, rest weeks included. Without a count, back to the first activity.
    public static func weeks(_ activities: [Activity], last count: Int? = nil, now: Date) -> [CalendarWeek] {
        let calendar = Calendar.training
        let byDay = Dictionary(grouping: activities) { calendar.startOfDay(for: $0.localStart) }
        var period = Period(.week, containing: now)
        let first = byDay.keys.min() ?? period.start
        var weeks: [CalendarWeek] = []
        while count.map({ weeks.count < $0 }) ?? (weeks.isEmpty || period.interval.end > first) {
            weeks.append(CalendarWeek(period, byDay: byDay))
            period = period.shifted(by: -1)
        }
        return weeks
    }

    private init(_ period: Period, byDay: [Date: [Activity]]) {
        self.period = period
        days = (0..<7).map { offset in
            let date = Calendar.training.date(byAdding: .day, value: offset, to: period.start)!
            return Day(date: date, activities: (byDay[date] ?? []).sorted { $0.localStart < $1.localStart })
        }
        let all = days.flatMap(\.activities)
        totals = Totals(all)
        sports = Sport.allCases.compactMap { sport in
            let totals = Totals(all.filter { $0.sport == sport })
            return totals.count > 0 ? SportTotals(sport: sport, totals: totals) : nil
        }
    }
}
