import Foundation
import KulvarModel

/// How regularly someone trains, by weeks. A day of rest is part of training and breaks nothing.
public struct TrainingRhythm: Equatable, Sendable {
    public struct Week: Identifiable, Equatable, Sendable {
        public var start: Date
        /// Days with at least one session, from 0 to 7.
        public var days: Int
        public var id: Date { start }
    }

    /// Weeks in a row with training, up to now. A week that is still running counts once it has a session, and does not
    /// end the row before that.
    public let streak: Int
    /// The Monday the current row began. Nil without one.
    public let streakStart: Date?
    /// The longest row there ever was, this one included.
    public let longest: Int
    /// The last weeks, oldest first. The last one is still running.
    public let weeks: [Week]
    /// Training days a week, over the weeks that are over. Nil before there is one.
    public let average: Double?

    public init(_ activities: [Activity], last count: Int = 12, now: Date) {
        let calendar = Calendar.training
        var days: [Date: Set<Date>] = [:]
        for activity in activities where activity.localStart <= now {
            days[Period(.week, containing: activity.localStart).start, default: []].insert(calendar.startOfDay(for: activity.localStart))
        }
        let current = Period(.week, containing: now)

        var row = 0, longest = 0
        var last: Date?
        for start in days.keys.sorted() {
            row = last?.addingTimeInterval(7 * 86_400) == start ? row + 1 : 1
            longest = max(longest, row)
            last = start
        }
        // The last row goes on only if it reaches this week or the one before.
        let isGoingOn = last.map { $0 >= current.shifted(by: -1).start } ?? false
        streak = isGoingOn ? row : 0
        streakStart = isGoingOn ? last?.addingTimeInterval(-Double(row - 1) * 7 * 86_400) : nil
        self.longest = longest

        weeks = (0..<count).reversed().map { ago in
            let start = current.shifted(by: -ago).start
            return Week(start: start, days: days[start]?.count ?? 0)
        }
        // Weeks before someone began say nothing about how they train.
        let first = days.keys.min() ?? current.start
        let over = weeks.dropLast().filter { $0.start >= first }
        average = over.isEmpty ? nil : Double(over.reduce(0) { $0 + $1.days }) / Double(over.count)
    }
}
