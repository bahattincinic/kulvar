import Foundation

/// What a watch noticed about one day outside of training. Whatever was not measured is nil.
public struct DailyHealth: Codable, Equatable, Sendable, Identifiable {
    /// Midnight in training time (see `Calendar.training`). A night belongs to the day it ends on.
    public var day: Date
    /// Seconds asleep.
    public var sleep: Double?
    public var deepSleep: Double?
    public var lightSleep: Double?
    public var remSleep: Double?
    /// Heart rate variability at night, in milliseconds. Sources measure it in different ways, so it is only ever
    /// compared with values of the same source.
    public var variability: Double?
    public var restingHeartRate: Double?
    public var steps: Double?

    public var id: Date { day }
    public var isEmpty: Bool { sleep == nil && variability == nil && restingHeartRate == nil && steps == nil }

    public init(
        day: Date, sleep: Double? = nil, deepSleep: Double? = nil, lightSleep: Double? = nil, remSleep: Double? = nil,
        variability: Double? = nil, restingHeartRate: Double? = nil, steps: Double? = nil
    ) {
        self.day = day
        self.sleep = sleep
        self.deepSleep = deepSleep
        self.lightSleep = lightSleep
        self.remSleep = remSleep
        self.variability = variability
        self.restingHeartRate = restingHeartRate
        self.steps = steps
    }
}

/// What someone weighed on a day.
public struct BodyWeight: Codable, Equatable, Sendable, Identifiable {
    /// Midnight in training time.
    public var day: Date
    public var kilograms: Double

    public var id: Date { day }

    /// Anything else is a slip of the finger or a scale that was not stood on.
    public static let plausible = 25.0...350.0

    public init(day: Date, kilograms: Double) {
        self.day = day
        self.kilograms = kilograms
    }
}

extension Calendar {
    /// Midnight of a day written as "2026-12-31", whatever follows it.
    public static func trainingDay(_ text: String) -> Date? {
        try? Date(String(text.prefix(10)), strategy: Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
    }

    public static func trainingDay(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
    }
}
