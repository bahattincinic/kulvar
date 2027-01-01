import KulvarModel
import KulvarStats
import SwiftUI

extension Sport {
    var title: LocalizedStringResource {
        switch self {
        case .run: "Run"
        case .ride: "Ride"
        case .swim: "Swim"
        case .strength: "Strength"
        case .multisport: "Multisport"
        case .walk: "Walk"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .dance: "Dance"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .run: "figure.run"
        case .ride: "figure.outdoor.cycle"
        case .swim: "figure.pool.swim"
        case .strength: "figure.strengthtraining.traditional"
        case .multisport: "figure.mixed.cardio"
        case .walk: "figure.walk"
        case .yoga: "figure.yoga"
        case .pilates: "figure.pilates"
        case .dance: "figure.dance"
        case .other: "figure.flexibility"
        }
    }
}

extension Metric {
    var title: LocalizedStringResource {
        switch self {
        case .distance: "Distance"
        case .duration: "Time"
        case .elevation: "Climb"
        case .count: "Sessions"
        }
    }

    func format(_ value: Double) -> String {
        switch self {
        case .distance: Format.kilometres(value)
        case .duration: Format.hours(value)
        case .elevation: Format.metres(value)
        case .count: value.formatted(.number.precision(.fractionLength(0)))
        }
    }

    /// What a chart axis counts in: kilometres, hours, metres or sessions.
    var axisDivisor: Double {
        switch self {
        case .distance: 1000
        case .duration: 3600
        case .elevation, .count: 1
        }
    }

    var axisUnit: LocalizedStringResource {
        switch self {
        case .distance: "km"
        case .duration: "hours"
        case .elevation: "m"
        case .count: "sessions"
        }
    }
}

extension Granularity {
    var title: LocalizedStringResource {
        switch self {
        case .week: "Week"
        case .month: "Month"
        case .year: "Year"
        }
    }
}

extension Period {
    var title: String {
        let style = Date.FormatStyle(timeZone: .gmt)
        switch granularity {
        case .week:
            let last = interval.end.addingTimeInterval(-86_400)
            return (start..<last).formatted(
                Date.IntervalFormatStyle(timeZone: .gmt).day().month(.abbreviated).year())
        case .month: return start.formatted(style.month(.wide).year())
        case .year: return start.formatted(style.year())
        }
    }

    /// A week without its year, unless that is an earlier one.
    func compactTitle(now: Date) -> String {
        guard granularity == .week, interval.end > Period(.year, containing: now).start else { return title }
        // The system's own range style adds the years when a week runs into the next one.
        let style = Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated)
        return "\(start.formatted(style)) – \(interval.end.addingTimeInterval(-86_400).formatted(style))"
    }

    var shortTitle: String {
        let style = Date.FormatStyle(timeZone: .gmt)
        switch granularity {
        case .week: return start.formatted(style.day().month(.abbreviated))
        case .month: return start.formatted(style.month(.abbreviated).year(.twoDigits))
        case .year: return start.formatted(style.year())
        }
    }
}
