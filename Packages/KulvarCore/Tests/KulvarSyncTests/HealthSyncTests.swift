import Foundation
import KulvarHealth
import KulvarRecording
import KulvarModel
import KulvarStorage
import Testing

@testable import KulvarSync

private let now = Date(timeIntervalSince1970: 1_790_000_000)

/// A Health whose contents can change between syncs. Every workout is a 2 km run at 5:00.
private actor FakeHealth: HealthReader {
    var workouts: [HealthWorkout]
    private(set) var recordingsRead = 0

    init(daysAgo: [Double]) {
        workouts = daysAgo.map {
            let start = now - $0 * 86_400
            return HealthWorkout(id: UUID(), typeKey: "running", start: start, end: start + 600, duration: 600, distance: 2000)
        }
    }

    func removeLast() { workouts.removeLast() }
    func hideAll() { workouts = [] }
    func requestAccess() {}
    func dateOfBirth() -> Date? { nil }
    func requestDays(_ measures: Set<RecoveryMeasure>) {}
    func days(in range: ClosedRange<Date>, _ measures: Set<RecoveryMeasure>) -> [DailyHealth] { days.filter { range.contains($0.day) } }
    var days: [DailyHealth] = []
    func set(_ days: [DailyHealth]) { self.days = days }
    func workouts(startingIn range: ClosedRange<Date>?) -> [HealthWorkout] {
        workouts.filter { range?.contains($0.start) ?? true }
    }
    func recording(of workout: HealthWorkout) -> Recording {
        recordingsRead += 1
        return Recording(
            heartRate: (0...60).map { .init(time: workout.start + Double($0) * 10, value: 150) },
            stretches: (0..<200).map {
                .init(start: workout.start + Double($0) * 3, end: workout.start + Double($0 + 1) * 3, distance: 10)
            })
    }
}

private func makeSync(_ health: FakeHealth) throws -> (HealthSync, ActivityStore) {
    let store = try ActivityStore()
    return (HealthSync(reader: health, store: store) { _ in "Run" }, store)
}

@Test func aHealthSyncFillsInWhatHealthDoesNotSay() async throws {
    let (sync, store) = try makeSync(FakeHealth(daysAgo: [3, 5]))
    try await sync.syncActivities(now: now)
    #expect(try await store.activities().map(\.name) == ["Run", "Run"])
    try await sync.syncDetails(now: now)
    let activity = try #require(try await store.activities().first)
    #expect(activity.averageHeartRate == 150)
    #expect(activity.heartRateZoneSeconds.reduce(0, +) == 600)
    let records = try await store.recordEntries()
    #expect(records.count == 2)
    #expect(abs(records[0].value - 300) < 0.01)
    #expect(try await sync.track(for: activity)?.laps.count == 2)
}

@Test func readingsAreReadOnceUnlessTheWorkoutIsNew() async throws {
    let health = FakeHealth(daysAgo: [0.1, 3, 5])
    let (sync, _) = try makeSync(health)
    try await sync.syncActivities(now: now)
    try await sync.syncDetails(now: now)
    #expect(await health.recordingsRead == 3)
    try await sync.syncActivities(now: now)
    try await sync.syncDetails(now: now)
    #expect(await health.recordingsRead == 4)
    try await sync.syncActivities(full: true, now: now)
    try await sync.syncDetails(now: now)
    #expect(await health.recordingsRead == 7)
}

@Test func deletedWorkoutsGoButLostPermissionDeletesNothing() async throws {
    let health = FakeHealth(daysAgo: [1, 2, 3])
    let (sync, store) = try makeSync(health)
    try await sync.syncActivities(now: now)
    await health.removeLast()
    try await sync.syncActivities(now: now)
    #expect(try await store.activities().count == 2)
    await health.hideAll()
    try await sync.syncActivities(now: now)
    #expect(try await store.activities().count == 2)
}
