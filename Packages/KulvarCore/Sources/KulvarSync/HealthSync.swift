import Foundation
import KulvarHealth
import KulvarModel
import KulvarStats
import KulvarStorage

/// Keeps the local copy up to date with Apple Health.
///
/// Health lists workouts at once, but has to be asked for the readings of each. Those give what Garmin would have
/// worked out: zones, best times and best power. Tracks are read again whenever they are shown, and never copied.
public struct HealthSync: TrainingSync {
    /// A watch can still be sending readings a while after the workout itself has arrived.
    static let settlingTime: TimeInterval = 24 * 3600
    /// Every save redraws the screens, so there is one for many activities.
    static let batchSize = 25

    private let reader: any HealthReader
    private let store: ActivityStore
    private let name: @Sendable (HealthWorkout) -> String

    /// Workouts in Apple Health have no names, so `name` gives them one.
    public init(reader: any HealthReader, store: ActivityStore, name: @escaping @Sendable (HealthWorkout) -> String) {
        self.reader = reader
        self.store = store
        self.name = name
    }

    public func syncActivities(full: Bool, progress: @Sendable (Int) async -> Void) async throws {
        try await syncActivities(full: full, now: .now, progress: progress)
    }

    func syncActivities(full: Bool = false, now: Date, progress: @Sendable (Int) async -> Void = { _ in }) async throws {
        try await reader.requestAccess()
        let workouts = try await reader.workouts(startingIn: nil)
        await progress(workouts.count)
        let known = Set(try await store.activities().map(\.id))
        // Workouts never change in Health: an edit is a new one in place of the old.
        let new = workouts.filter { !known.contains($0.activityID) }
        try await store.save(try new.map { ($0.activity(name: name($0)), try Self.json([:])) })
        // Without permission Health looks empty. That must not empty Kulvar too.
        if !workouts.isEmpty { try await store.delete(ids: known.subtracting(workouts.map(\.activityID))) }
        if full { try await store.markFilesPending() }
        try await store.set(now, for: .lastSync)
    }

    public func syncDetails(progress: @Sendable (Int, Int) async -> Void) async throws {
        try await syncDetails(now: .now, progress: progress)
    }

    func syncDetails(now: Date, progress: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws {
        let pending = Set(try await store.pendingFiles())
        guard !pending.isEmpty else { return }
        let workouts = try await reader.workouts(startingIn: nil).filter { pending.contains($0.activityID) }
        let birth = try await reader.dateOfBirth()
        for lower in stride(from: 0, to: workouts.count, by: Self.batchSize) {
            let batch = workouts[lower..<min(lower + Self.batchSize, workouts.count)]
            var entries: [(activity: Activity, json: Data)] = []
            for (index, workout) in batch.enumerated() {
                try Task.checkCancellation()
                await progress(lower + index, workouts.count)
                entries.append(try details(of: workout, try await reader.recording(of: workout), birth: birth))
            }
            try await store.save(entries)
            for workout in batch where now.timeIntervalSince(workout.end) > Self.settlingTime {
                try await store.setFileState(.downloaded, for: workout.activityID)
            }
        }
    }

    public func track(for activity: Activity) async throws -> Track? {
        let range = activity.start.addingTimeInterval(-2)...activity.start.addingTimeInterval(2)
        guard let workout = try await reader.workouts(startingIn: range).first(where: { $0.activityID == activity.id })
        else { return nil }
        return try await reader.recording(of: workout).track(sport: activity.sport)
    }

    public func syncDays(now: Date) async throws {
        try await reader.requestDays()
        let range = DaySpan.range(since: try await store.date(for: .lastDays), reach: 363, now: now)
        let days = try await reader.days(in: range)
        try await store.replaceDays(from: range.lowerBound, with: days)
        // Health looks empty until permission is given, and then all of it is wanted.
        if !days.isEmpty { try await store.set(now, for: .lastDays) }
    }

    /// Weights of Apple Health are read apart from the training, because they can be wanted with any source.
    public func syncWeights(now: Date) async throws {}

    private func details(
        of workout: HealthWorkout, _ recording: HealthRecording, birth: Date?
    ) throws -> (activity: Activity, json: Data) {
        var activity = workout.activity(name: name(workout))
        let rates = recording.heartRate.map(\.value)
        if activity.averageHeartRate == nil, !rates.isEmpty {
            activity.averageHeartRate = rates.reduce(0, +) / Double(rates.count)
            activity.maxHeartRate = rates.max()
        }
        activity.heartRateZoneSeconds = recording.zoneSeconds(
            maximumHeartRate: HealthRecording.maximumHeartRate(bornOn: birth, at: workout.start))
        if workout.climb == nil { activity.elevationGain = recording.climb ?? 0 }

        let track = recording.power.isEmpty ? nil : recording.track(sport: activity.sport)
        return (activity, try Self.json(recording.garminBests(sport: activity.sport, track: track)))
    }

    private static func json(_ values: [String: Double]) throws -> Data {
        try JSONSerialization.data(withJSONObject: values, options: .sortedKeys)
    }
}
