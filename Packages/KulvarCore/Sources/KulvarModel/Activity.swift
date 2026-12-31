import Foundation

/// One training session as shown in lists and used in statistics. Units are SI: metres, seconds, m/s.
public struct Activity: Identifiable, Hashable, Codable, Sendable {
    public var id: Int64
    public var name: String
    public var typeKey: String
    public var sport: Sport
    public var start: Date
    /// The wall-clock start, stored as if it were UTC, so an activity stays on the day it was done
    /// whatever time zone it is viewed in. Read it only with `Calendar.training`.
    public var localStart: Date
    public var duration: Double
    public var movingDuration: Double?
    public var distance: Double
    public var elevationGain: Double
    public var averageSpeed: Double?
    public var averageHeartRate: Double?
    public var maxHeartRate: Double?
    public var averagePower: Double?
    public var normalizedPower: Double?
    public var calories: Double?
    public var trainingLoad: Double?
    public var vo2Max: Double?
    public var heartRateZoneSeconds: [Double]
    public var powerZoneSeconds: [Double]
    public var locationName: String?
    public var isManual: Bool
    /// Whether it was marked as a race where it comes from. Nil when that says nothing.
    public var isRace: Bool?

    public init(
        id: Int64, name: String, typeKey: String, start: Date, localStart: Date, duration: Double,
        movingDuration: Double? = nil, distance: Double = 0, elevationGain: Double = 0,
        averageSpeed: Double? = nil, averageHeartRate: Double? = nil, maxHeartRate: Double? = nil,
        averagePower: Double? = nil, normalizedPower: Double? = nil, calories: Double? = nil,
        trainingLoad: Double? = nil, vo2Max: Double? = nil, heartRateZoneSeconds: [Double] = [],
        powerZoneSeconds: [Double] = [],
        locationName: String? = nil, isManual: Bool = false, isRace: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.typeKey = typeKey
        self.sport = Sport(garminTypeKey: typeKey)
        self.start = start
        self.localStart = localStart
        self.duration = duration
        self.movingDuration = movingDuration
        self.distance = distance
        self.elevationGain = elevationGain
        self.averageSpeed = averageSpeed
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.averagePower = averagePower
        self.normalizedPower = normalizedPower
        self.calories = calories
        self.trainingLoad = trainingLoad
        self.vo2Max = vo2Max
        self.heartRateZoneSeconds = heartRateZoneSeconds
        self.powerZoneSeconds = powerZoneSeconds
        self.locationName = locationName
        self.isManual = isManual
        self.isRace = isRace
    }
}

extension Calendar {
    /// Monday-first UTC calendar that matches `Activity.localStart`.
    public static let training: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// The current wall-clock time in the `localStart` convention.
    public static func trainingNow(_ now: Date = .now, in zone: TimeZone = .current) -> Date {
        now.addingTimeInterval(TimeInterval(zone.secondsFromGMT(for: now)))
    }
}
