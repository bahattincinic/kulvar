import Foundation

/// What can be followed from day to day besides training.
public enum RecoveryMeasure: String, CaseIterable, Identifiable, Codable, Sendable {
    case sleep, variability, restingHeartRate, steps

    public var id: String { rawValue }

    public func value(_ day: DailyHealth) -> Double? {
        switch self {
        case .sleep: day.sleep
        case .variability: day.variability
        case .restingHeartRate: day.restingHeartRate
        case .steps: day.steps
        }
    }

    /// Takes this measure, with all that belongs to it, from another day.
    func copy(from other: DailyHealth, to day: inout DailyHealth) {
        switch self {
        case .sleep: (day.sleep, day.deepSleep, day.lightSleep, day.remSleep) = (other.sleep, other.deepSleep, other.lightSleep, other.remSleep)
        case .variability: day.variability = other.variability
        case .restingHeartRate: day.restingHeartRate = other.restingHeartRate
        case .steps: day.steps = other.steps
        }
    }
}

/// Where something measured by the day comes from. Each place is kept apart, so either can be given up alone.
public enum DailyOrigin: String, Sendable {
    /// The account the activities come from.
    case source
    case appleHealth
}

extension DailyHealth {
    /// Each measure from one place only. They are never added up or used to fill each other's gaps: a watch may have
    /// written the same steps to both, and heart rate variability is not the same thing everywhere.
    public static func combined(_ source: [DailyHealth], _ other: [DailyHealth], taking measures: Set<RecoveryMeasure>) -> [DailyHealth] {
        var days: [Date: DailyHealth] = [:]
        for (list, wanted) in [(source, Set(RecoveryMeasure.allCases).subtracting(measures)), (other, measures)] {
            for day in list {
                for measure in wanted { measure.copy(from: day, to: &days[day.day, default: DailyHealth(day: day.day)]) }
            }
        }
        return days.values.filter { !$0.isEmpty }.sorted { $0.day < $1.day }
    }
}
