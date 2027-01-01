import Foundation
import KulvarHealth
import KulvarRecording
import KulvarModel

/// A stand-in for Apple Health with the workouts of the demo athlete.
public struct DemoHealth: HealthReader {
    private let athlete: DemoAthlete

    public init(now: Date = Calendar.trainingNow()) { athlete = DemoAthlete(now: now) }

    public func requestAccess() {}
    public func dateOfBirth() -> Date? { Date(timeIntervalSince1970: 500_000_000) }

    public func requestDays(_ measures: Set<RecoveryMeasure>) {}
    public func days(in range: ClosedRange<Date>, _ measures: Set<RecoveryMeasure>) -> [DailyHealth] {
        DailyHealth.combined([], DemoBody(athlete).days.filter { range.contains($0.day) }, taking: measures)
    }

    public func workouts(startingIn range: ClosedRange<Date>?) -> [HealthWorkout] {
        athlete.activities.filter { range?.contains($0.start) ?? true }.map { activity in
            HealthWorkout(
                id: Self.uuid(activity.id), typeKey: activity.typeKey, start: activity.start,
                end: activity.start + activity.duration, duration: activity.duration, distance: activity.distance,
                calories: activity.calories, averageHeartRate: activity.averageHeartRate,
                maxHeartRate: activity.maxHeartRate, averagePower: activity.averagePower)
        }
    }

    public func recording(of workout: HealthWorkout) -> Recording {
        guard let activity = athlete.activities.first(where: { Self.uuid($0.id) == workout.id }) else { return .init() }
        let track = athlete.track(for: activity)
        func readings(_ value: KeyPath<Track.Sample, Double?>) -> [Recording.Reading] {
            track.samples.compactMap { sample in sample[keyPath: value].map { .init(time: sample.time, value: $0) } }
        }
        return Recording(
            places: track.samples.compactMap { sample in
                guard let latitude = sample.latitude, let longitude = sample.longitude else { return nil }
                return .init(
                    time: sample.time, latitude: latitude, longitude: longitude, altitude: sample.altitude,
                    speed: sample.speed)
            },
            heartRate: readings(\.heartRate), power: readings(\.power),
            stretches: zip(track.samples, track.samples.dropFirst()).compactMap { from, to in
                guard let start = from.distance, let end = to.distance else { return nil }
                return .init(start: from.time, end: to.time, distance: end - start)
            },
            lengths: track.lengths)
    }

    private static func uuid(_ id: Int64) -> UUID {
        UUID(uuidString: String(format: "%08X-%04X-4000-8000-000000000000", Int(id >> 16), Int(id & 0xFFFF)))!
    }
}
