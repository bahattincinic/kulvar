import Foundation
import KulvarModel

/// A stretch of sleep the way Apple Health keeps it: many for a night, and from every app that watches.
public struct SleepStretch: Equatable, Sendable {
    public enum Phase: Sendable { case deep, light, rem, unknown }

    public var start: Date
    public var end: Date
    public var phase: Phase
    public var source: String

    public init(start: Date, end: Date, phase: Phase, source: String) {
        self.start = start
        self.end = end
        self.phase = phase
        self.source = source
    }

    /// Nights by the day they end on. A day runs from six in the evening, so that going to bed early or late makes no
    /// difference, and a nap in the afternoon counts with the night before it.
    ///
    /// Two apps that watched the same night would add up to twice the sleep. The one that knows the phases is taken, and
    /// among those the one that saw the most.
    public static func nights(_ stretches: [SleepStretch], in zone: TimeZone) -> [DailyHealth] {
        let days = Dictionary(grouping: stretches) { stretch in
            Calendar.training.startOfDay(for: Calendar.trainingNow(stretch.start, in: zone).addingTimeInterval(6 * 3600))
        }
        return days.compactMap { day, stretches in
            let nights = Dictionary(grouping: stretches, by: \.source).values.map { night(day, $0) }
            return nights.max { ($0.deepSleep != nil ? 1 : 0, $0.sleep ?? 0) < ($1.deepSleep != nil ? 1 : 0, $1.sleep ?? 0) }
        }.filter { ($0.sleep ?? 0) > 0 }.sorted { $0.day < $1.day }
    }

    private static func night(_ day: Date, _ stretches: [SleepStretch]) -> DailyHealth {
        var seconds: [Phase: Double] = [:]
        var reached = Date.distantPast
        for stretch in stretches.sorted(by: { $0.start < $1.start }) {
            // What was seen twice counts once.
            let start = max(stretch.start, reached)
            guard stretch.end > start else { continue }
            seconds[stretch.phase, default: 0] += stretch.end.timeIntervalSince(start)
            reached = stretch.end
        }
        let knowsPhases = seconds.keys.contains { $0 != .unknown }
        return DailyHealth(
            day: day, sleep: seconds.values.reduce(0, +), deepSleep: knowsPhases ? seconds[.deep] ?? 0 : nil,
            lightSleep: knowsPhases ? seconds[.light] ?? 0 : nil, remSleep: knowsPhases ? seconds[.rem] ?? 0 : nil)
    }
}
