import Foundation
import KulvarModel
import KulvarStorage

/// Fills this device's copy from one source.
public protocol TrainingSync: Sendable {
    /// Brings the list of activities up to date. `progress` receives how many were read so far.
    func syncActivities(full: Bool, progress: @Sendable (Int) async -> Void) async throws
    /// Reads what each activity still lacks. `progress` receives (done, total).
    func syncDetails(progress: @Sendable (Int, Int) async -> Void) async throws
    /// The recorded track, or nil when there is none.
    func track(for activity: Activity) async throws -> Track?
}

/// Fills this device's copy of what is measured by the day.
public protocol DailySource: Sendable {
    /// Brings sleep, steps and the like up to date. Only called once a person wants to see them.
    func syncDays(now: Date) async throws
    /// Brings the weights that the source knows up to date.
    func syncWeights(now: Date) async throws
}

/// The part of the days and weights that a sync has to read.
enum DaySpan {
    /// Watches hand in nights late, and people correct what they weighed.
    static let lookBack = 7.0

    /// From the first day to read to today, in training time.
    static func range(since last: Date?, reach: Double, now: Date) -> ClosedRange<Date> {
        let today = Calendar.training.startOfDay(for: Calendar.trainingNow(now))
        let oldest = today.addingTimeInterval(-reach * 86_400)
        guard let last else { return oldest...today }
        let recent = Calendar.training.startOfDay(for: Calendar.trainingNow(last)).addingTimeInterval(-lookBack * 86_400)
        return min(max(recent, oldest), today)...today
    }
}

extension SyncEngine: TrainingSync {
    public func syncActivities(full: Bool, progress: @Sendable (Int) async -> Void) async throws {
        let _: Summary = try await syncActivities(full: full, now: .now, progress: progress)
    }

    public func syncDetails(progress: @Sendable (Int, Int) async -> Void) async throws {
        try await downloadFiles(progress: progress)
    }

    public func track(for activity: Activity) async throws -> Track? { try await track(for: activity.id) }
}

extension SyncEngine: DailySource {
    public func syncDays(now: Date) async throws {
        let range = DaySpan.range(since: try await store.date(for: .lastDays), reach: 363, now: now)
        let days = try await client.days(from: range.lowerBound, to: range.upperBound)
        try await store.replaceDays(from: range.lowerBound, with: days)
        try await store.set(now, for: .lastDays)
    }

    public func syncWeights(now: Date) async throws {
        let range = DaySpan.range(since: try await store.date(for: .lastWeights), reach: 2 * 364 - 1, now: now)
        let weights = try await client.weights(from: range.lowerBound, to: range.upperBound)
        try await store.replaceWeights(from: range.lowerBound, of: .source, with: weights)
        try await store.set(now, for: .lastWeights)
    }
}
