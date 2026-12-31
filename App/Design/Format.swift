import Foundation
import KulvarModel

/// Turns SI values into what athletes read.
enum Format {
    static func kilometres(_ metres: Double) -> String {
        let value = metres / 1000
        return "\(value.formatted(.number.precision(.fractionLength(value < 100 ? 1 : 0)))) km"
    }

    static func metres(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0)))) m"
    }

    /// Pool distances are read in metres, everything else in kilometres.
    static func distance(_ activity: Activity) -> String {
        activity.sport == .swim ? metres(activity.distance) : kilometres(activity.distance)
    }

    /// "7h 05m", for totals.
    static func hours(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        let restText = hours > 0 && rest < 10 ? "0\(rest)" : "\(rest)"
        return hours > 0
            ? String(localized: "\(hours)h \(restText)m", comment: "Duration in hours and minutes")
            : String(localized: "\(restText)m", comment: "Duration in minutes")
    }

    /// "1:24:05" or "4:32", for single efforts.
    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let duration = Duration.seconds(total)
        return duration.formatted(
            total >= 3600 ? .time(pattern: .hourMinuteSecond) : .time(pattern: .minuteSecond))
    }

    /// Pace on foot and in water, speed on wheels.
    static func effort(_ speed: Double?, sport: Sport) -> String? {
        effortValue(speed, sport: sport).map { "\($0) \(effortUnit(sport))" }
    }

    static func effortUnit(_ sport: Sport) -> String {
        switch sport {
        case .run, .walk: "/km"
        case .swim: "/100m"
        default: "km/h"
        }
    }

    /// Without the unit, for columns that name it once.
    static func effortValue(_ speed: Double?, sport: Sport) -> String? {
        guard let speed, speed > 0.1 else { return nil }
        switch sport {
        case .run, .walk: return clock(1000 / speed)
        case .swim: return clock(100 / speed)
        default: return (speed * 3.6).formatted(.number.precision(.fractionLength(1)))
        }
    }

    /// "5 s", "20 min" or "1 h", for the length of an effort.
    static func shortDuration(_ seconds: Int) -> String {
        switch seconds {
        case ..<60: String(localized: "\(seconds) s", comment: "Seconds")
        case ..<3600: String(localized: "\(seconds / 60) min", comment: "Minutes")
        default: String(localized: "\(seconds / 3600) h", comment: "Hours")
        }
    }

    static func portion(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }

    static func signed(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))
    }

    static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))
    }

    /// For sentences such as "12% more", where the word carries the sign.
    static func share(_ value: Double) -> String {
        abs(value).formatted(.percent.precision(.fractionLength(0)))
    }

    static func tenths(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    /// "19–24 °C", or one number when they are the same.
    static func degrees(_ range: ClosedRange<Double>) -> String {
        let (low, high) = (whole(range.lowerBound), whole(range.upperBound))
        return low == high ? "\(low) °C" : "\(low)–\(high) °C"
    }

    /// "9.5K" for an axis, where there is little room.
    static func compact(_ value: Double) -> String { value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))) }

    /// "74.6 kg", for a body. A scale is not more exact than that.
    static func bodyWeight(_ kilograms: Double) -> String { "\(tenths(kilograms)) kg" }

    static func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }

    /// Formats a `localStart`, which carries wall-clock time as UTC.
    static func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.abbreviated).day().month(.abbreviated).year())
    }

    static func shortDay(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated).year())
    }

    static func dayWithoutYear(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.abbreviated).day().month(.abbreviated))
    }

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: .gmt).hour().minute())
    }

    static func dayAndTime(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(timeZone: .gmt).weekday(.wide).day().month(.wide).year().hour().minute())
    }
}
