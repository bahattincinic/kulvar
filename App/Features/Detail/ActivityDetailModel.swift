import KulvarModel
import KulvarStats
import Observation

/// Reads the recording of one activity and works out what its page shows.
@MainActor @Observable
final class ActivityDetailModel {
    enum Content {
        case loading
        case loaded(Loaded)
        case noFile
        case failed(SyncFailure)
    }

    struct Loaded {
        var track: Track
        var profile: TrackProfile
        var powerBests: [Int: Double]
        var powerBestsBefore: [Int: Double] = [:]
        var drift: Double?
    }

    /// Where the page gets its parts from.
    struct Lookup: Sendable {
        var track: @MainActor @Sendable (Activity) async throws -> Track?
        var readings: @MainActor @Sendable (Activity) async -> Readings
        var powerBests: @MainActor @Sendable (Activity) async -> [Int: Double]
    }

    private(set) var content = Content.loading
    private(set) var readings = Readings()
    private var request = 0

    var isLoading: Bool { if case .loading = content { true } else { false } }
    var loaded: Loaded? { if case .loaded(let loaded) = content { loaded } else { nil } }

    /// Only the newest call has a say, however long the ones before it take.
    func load(_ activity: Activity, from lookup: Lookup) async {
        request += 1
        let request = request
        func isCurrent() -> Bool { request == self.request }
        content = .loading
        var readings = await lookup.readings(activity)
        guard isCurrent() else { return }
        self.readings = readings
        do {
            guard let track = try await lookup.track(activity) else {
                if isCurrent() { content = .noFile }
                return
            }
            let sport = activity.sport
            var loaded = await inBackground {
                Loaded(
                    track: track, profile: TrackProfile(track), powerBests: PowerCurve.bests(of: track),
                    drift: AerobicDrift.value(of: track, sport: sport))
            }
            readings.fill(from: loaded.track, sport: sport)
            if !loaded.powerBests.isEmpty { loaded.powerBestsBefore = await lookup.powerBests(activity) }
            guard isCurrent() else { return }
            self.readings = readings
            content = .loaded(loaded)
        } catch {
            guard isCurrent() else { return }
            // Also when the download was ended by something other than leaving the page: there has to be a way on.
            content = .failed(SyncFailure.isCancellation(error) ? .other : SyncFailure(error))
        }
    }
}

extension ActivityDetailModel.Lookup {
    @MainActor init(_ training: TrainingStore) {
        self.init(track: training.track, readings: training.readings, powerBests: training.powerBests)
    }
}
