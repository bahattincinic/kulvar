import Foundation
import KulvarModel
import KulvarRecording

/// A workout as Apple Health lists it, free of HealthKit's own types so that it can be tested on a Mac.
public struct HealthWorkout: Equatable, Sendable {
    public var id: UUID
    /// In Garmin's words, which the rest of Kulvar sorts sports by.
    public var typeKey: String
    public var start: Date
    public var end: Date
    /// Without the pauses.
    public var duration: Double
    public var secondsFromGMT: Int
    public var distance: Double
    public var climb: Double?
    public var calories: Double?
    public var averageHeartRate: Double?
    public var maxHeartRate: Double?
    public var averagePower: Double?
    /// Typed in by hand.
    public var isManual: Bool

    public init(
        id: UUID, typeKey: String, start: Date, end: Date, duration: Double, secondsFromGMT: Int = 0,
        distance: Double = 0, climb: Double? = nil, calories: Double? = nil, averageHeartRate: Double? = nil,
        maxHeartRate: Double? = nil, averagePower: Double? = nil, isManual: Bool = false
    ) {
        self.id = id
        self.typeKey = typeKey
        self.start = start
        self.end = end
        self.duration = duration
        self.secondsFromGMT = secondsFromGMT
        self.distance = distance
        self.climb = climb
        self.calories = calories
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.averagePower = averagePower
        self.isManual = isManual
    }

    /// Activities are numbered. Half of a random UUID is still far more than enough to tell them apart.
    public var activityID: Int64 {
        withUnsafeBytes(of: id.uuid) { Int64(bigEndian: $0.loadUnaligned(as: Int64.self)) & .max }
    }

    public func activity(name: String) -> Activity {
        Activity(
            id: activityID, name: name, typeKey: typeKey, start: start,
            localStart: start.addingTimeInterval(TimeInterval(secondsFromGMT)), duration: duration,
            movingDuration: duration, distance: distance, elevationGain: climb ?? 0,
            averageSpeed: distance > 0 && duration > 0 ? distance / duration : nil,
            averageHeartRate: averageHeartRate, maxHeartRate: maxHeartRate, averagePower: averagePower,
            calories: calories, isManual: isManual)
    }
}

/// Where workouts come from: Apple Health on an iPhone, an invented athlete in the demo and the tests.
public protocol HealthReader: Sendable {
    /// Asks for permission. Shows nothing when that was done before.
    func requestAccess() async throws
    /// Workouts that start in the range, or all of them.
    func workouts(startingIn range: ClosedRange<Date>?) async throws -> [HealthWorkout]
    func recording(of workout: HealthWorkout) async throws -> Recording
    func dateOfBirth() async throws -> Date?

    /// Asks for sleep, steps and the like, which nobody needs who does not want to see them.
    func requestDays(_ measures: Set<RecoveryMeasure>) async throws
    /// The days that begin in the range, with these measures only.
    func days(in range: ClosedRange<Date>, _ measures: Set<RecoveryMeasure>) async throws -> [DailyHealth]
}

/// Apple Health can only be read while the iPhone is unlocked.
public struct HealthLocked: Error {
    public init() {}
}
