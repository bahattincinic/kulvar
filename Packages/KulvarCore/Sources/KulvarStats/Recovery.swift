import Foundation
import KulvarModel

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
}

/// How a person's days compare with their own usual. There is no score: nobody's body is an average of others.
public struct Recovery: Sendable {
    public enum Standing: String, Codable, Sendable { case below, usual, above }

    public struct Reading: Equatable, Sendable {
        public var day: Date
        public var value: Double
        /// The mean of the four weeks before, and the band most of those days were in. Nil until there are enough of them.
        public var usual: Double?
        public var range: ClosedRange<Double>?

        public var standing: Standing? {
            guard let range else { return nil }
            return value < range.lowerBound ? .below : value > range.upperBound ? .above : .usual
        }
    }

    public struct Point: Equatable, Sendable, Identifiable {
        public var day: Date
        public var value: Double
        public var id: Date { day }

        public init(day: Date, value: Double) {
            self.day = day
            self.value = value
        }
    }

    /// Days that make up what is usual, and how many of them have to have a value.
    static let window = 28
    static let enough = 7

    /// Oldest first.
    public let days: [DailyHealth]
    private let today: Date

    public init(_ days: [DailyHealth], now: Date) {
        today = Calendar.training.startOfDay(for: now)
        self.days = days.filter { $0.day <= Calendar.training.startOfDay(for: now) }.sorted { $0.day < $1.day }
    }

    /// The measures there is anything of in the last four weeks. Nobody is shown an empty row for a watch that was
    /// not worn at night.
    public var measures: [RecoveryMeasure] {
        RecoveryMeasure.allCases.filter { measure in recent(Self.window).contains { measure.value($0) != nil } }
    }

    private func recent(_ count: Int, before end: Int = 0) -> [DailyHealth] {
        let last = today.addingTimeInterval(-Double(end) * 86_400)
        let first = last.addingTimeInterval(-Double(count - 1) * 86_400)
        return days.filter { $0.day >= first && $0.day <= last }
    }

    /// The newest value that is not older than three days, against the four weeks before it. Today's steps are still
    /// being taken, so for those it is yesterday's.
    public func latest(_ measure: RecoveryMeasure) -> Reading? {
        let end = measure == .steps ? today.addingTimeInterval(-86_400) : today
        let oldest = today.addingTimeInterval(-3 * 86_400)
        guard let day = days.last(where: { $0.day <= end && $0.day >= oldest && measure.value($0) != nil }),
            let value = measure.value(day)
        else { return nil }
        let first = day.day.addingTimeInterval(-Double(Self.window) * 86_400)
        let before = days.filter { $0.day >= first && $0.day < day.day }.compactMap(measure.value)
        guard before.count >= Self.enough else { return Reading(day: day.day, value: value) }
        let mean = before.reduce(0, +) / Double(before.count)
        let spread = (before.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(before.count - 1)).squareRoot()
        return Reading(day: day.day, value: value, usual: mean, range: (mean - spread)...(mean + spread))
    }

    public func points(_ measure: RecoveryMeasure, last count: Int) -> [Point] {
        recent(count).compactMap { day in measure.value(day).map { Point(day: day.day, value: $0) } }
    }

    /// The mean of the seven days up to each day, where at least three of them have a value.
    public func trend(_ measure: RecoveryMeasure, last count: Int) -> [Point] {
        let values = Dictionary(days.compactMap { day in measure.value(day).map { (day.day, $0) } }) { $1 }
        return (0..<count).reversed().compactMap { ago in
            let day = today.addingTimeInterval(-Double(ago) * 86_400)
            let week = (0..<7).compactMap { values[day.addingTimeInterval(-Double($0) * 86_400)] }
            return week.count >= 3 ? Point(day: day, value: week.reduce(0, +) / Double(week.count)) : nil
        }
    }

    /// The mean of the last week, against the four weeks before it.
    public func week(_ measure: RecoveryMeasure) -> (now: Double, before: Double)? {
        // Today is not over for steps, and a night is known in the morning.
        let skipped = measure == .steps ? 1 : 0
        let now = recent(7, before: skipped).compactMap(measure.value)
        let before = recent(Self.window, before: 7 + skipped).compactMap(measure.value)
        guard now.count >= 3, before.count >= Self.enough else { return nil }
        return (now.reduce(0, +) / Double(now.count), before.reduce(0, +) / Double(before.count))
    }

    /// What the last week says when training and rest are put side by side.
    public enum Finding: Equatable, Sendable {
        /// More training than usual, while something says that the body has not caught up.
        case loadUpRestDown(load: Double, signs: [RecoveryMeasure])
        /// No more training than usual, and still such a sign.
        case restDown(signs: [RecoveryMeasure])
        case loadUpRestSteady(load: Double)
        case steady
    }

    /// - Parameter load: The training load of every day, oldest first, up to today.
    public func finding(load: [Fitness.Day]) -> Finding? {
        var signs: [RecoveryMeasure] = []
        var isKnown = false
        if let sleep = week(.sleep) {
            isKnown = true
            if sleep.before - sleep.now >= 30 * 60 { signs.append(.sleep) }
        }
        if let variability = week(.variability) {
            isKnown = true
            if variability.now < variability.before * 0.9 { signs.append(.variability) }
        }
        if let rate = week(.restingHeartRate) {
            isKnown = true
            if rate.now - rate.before >= 3 { signs.append(.restingHeartRate) }
        }
        guard isKnown else { return nil }
        let loads = load.map(\.load)
        let now = loads.suffix(7).reduce(0, +)
        let before = loads.dropLast(7).suffix(Self.window).reduce(0, +) / 4
        let change = before > 0 && loads.count >= 35 ? now / before - 1 : 0
        if change >= 0.15 { return signs.isEmpty ? .loadUpRestSteady(load: change) : .loadUpRestDown(load: change, signs: signs) }
        return signs.isEmpty ? .steady : .restDown(signs: signs)
    }
}
