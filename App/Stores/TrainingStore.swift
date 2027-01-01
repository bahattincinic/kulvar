import Foundation
import KulvarModel
import KulvarStats
import KulvarStorage
import KulvarSync
import Observation

/// The activities of the open session, and what can be looked up about each.
@MainActor @Observable
final class TrainingStore {
    private(set) var activities: [Activity] = []
    /// Called with every new list.
    @ObservationIgnored var onChange: ([Activity]) async -> Void = { _ in }
    /// Called when the list cannot be read.
    @ObservationIgnored var onFailure: (any Error) -> Void = { _ in }

    private var session: Session?
    @ObservationIgnored private var observation: Task<Void, Never>?

    func open(_ session: Session) {
        self.session = session
        observation = Task { [weak self] in
            do {
                for try await activities in session.store.activityUpdates() {
                    guard !Task.isCancelled else { return }
                    self?.activities = activities
                    await self?.onChange(activities)
                }
            } catch { self?.onFailure(error) }
        }
    }

    func stop() async {
        observation?.cancel()
        await observation?.value
    }

    func close() {
        session = nil
        activities = []
    }

    func track(for activity: Activity) async throws -> Track? {
        guard let engine = session?.engine else { return nil }
        // Reading and decoding a file takes a moment, so it stays off the main actor.
        return try await inBackground { try await engine.track(for: activity) }
    }

    /// What the source said about an activity besides the numbers of the lists.
    func readings(of activity: Activity) async -> Readings {
        (try? await session?.store.readings(of: activity.id)) ?? Readings()
    }

    /// The original FIT file, once it has been downloaded.
    func file(for activity: Activity) -> Data? { session?.files.read(activity.id) }

    func records() async -> [Records.Record] {
        guard let store = session?.store, let entries = try? await store.recordEntries() else { return [] }
        let activities = activities
        return await inBackground { Records(activities, entries: entries).records }
    }

    /// The best power for each duration in the 90 days before an activity, in the same sport.
    func powerBests(before activity: Activity) async -> [Int: Double] {
        let end = activity.localStart.addingTimeInterval(-1)
        let range = end.addingTimeInterval(-90 * 24 * 3600)...end
        return (try? await session?.store.powerBests(activity.sport, durations: PowerCurve.durations, in: range)) ?? [:]
    }

    /// The best 20 minutes of the last 90 days, less 5%: the usual way to estimate an FTP.
    func suggestedFTP() async -> Double? {
        let now = Calendar.trainingNow()
        let bests = try? await session?.store.powerBests(.ride, durations: [1200], in: now.addingTimeInterval(-90 * 86_400)...now)
        return bests?[1200].map { ($0 * 0.95).rounded() }
    }
}
