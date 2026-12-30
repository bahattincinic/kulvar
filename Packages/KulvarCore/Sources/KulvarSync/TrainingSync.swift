import KulvarModel

/// Fills this device's copy from one source.
public protocol TrainingSync: Sendable {
    /// Brings the list of activities up to date. `progress` receives how many were read so far.
    func syncActivities(full: Bool, progress: @Sendable (Int) async -> Void) async throws
    /// Reads what each activity still lacks. `progress` receives (done, total).
    func syncDetails(progress: @Sendable (Int, Int) async -> Void) async throws
    /// The recorded track, or nil when there is none.
    func track(for activity: Activity) async throws -> Track?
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
