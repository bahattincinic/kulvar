import Foundation
import KulvarModel

public enum Granularity: String, CaseIterable, Identifiable, Codable, Sendable {
    case week, month, year
    public var id: String { rawValue }

    var component: Calendar.Component {
        switch self {
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }
}

/// A calendar week, month or year in training time (see `Calendar.training`).
public struct Period: Hashable, Sendable, Identifiable {
    public var granularity: Granularity
    public var interval: DateInterval

    public init(_ granularity: Granularity, containing date: Date) {
        self.granularity = granularity
        interval = Calendar.training.dateInterval(of: granularity.component, for: date)!
    }

    public var id: Date { interval.start }
    public var start: Date { interval.start }

    public func contains(_ date: Date) -> Bool { date >= interval.start && date < interval.end }

    public func shifted(by count: Int) -> Period {
        Period(
            granularity,
            containing: Calendar.training.date(byAdding: granularity.component, value: count, to: start)!)
    }

    /// The part of this period that had passed when `reference` was as old as it is at `now`.
    /// On a Wednesday, last week is cut to Monday to Wednesday, so an unfinished week is compared fairly.
    public func elapsed(like reference: Period, at now: Date) -> DateInterval {
        guard reference.contains(now) else { return interval }
        let days = Calendar.training.dateComponents([.day], from: reference.start, to: now).day! + 1
        let end = Calendar.training.date(byAdding: .day, value: days, to: start)!
        return DateInterval(start: start, end: min(end, interval.end))
    }
}
