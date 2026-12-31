import Foundation
import KulvarModel

/// Which activities a list shows: one sport or all, a range of days or all time, and a search.
public struct ActivityFilter: Equatable, Sendable {
    public var sport: Sport?
    /// Whole days in training time. The end is the first moment after the last day.
    public var dates: DateInterval?
    public var search: String

    public init(sport: Sport? = nil, dates: DateInterval? = nil, search: String = "") {
        self.sport = sport
        self.dates = dates
        self.search = search
    }

    /// `note` is what the person wrote about it, and is searched too.
    public func matches(_ activity: Activity, note: String = "") -> Bool {
        (sport == nil || activity.sport == sport)
            && dates.map { activity.localStart >= $0.start && activity.localStart < $0.end } ?? true
            && (search.isEmpty || activity.name.localizedStandardContains(search)
                || note.localizedStandardContains(search) || activity.locationName?.localizedStandardContains(search) == true)
    }

    /// From one day to another, both included, in either order.
    public static func days(from first: Date, through last: Date) -> DateInterval {
        let calendar = Calendar.training
        let end = calendar.startOfDay(for: max(first, last))
        return DateInterval(
            start: calendar.startOfDay(for: min(first, last)), end: calendar.date(byAdding: .day, value: 1, to: end)!)
    }
}
