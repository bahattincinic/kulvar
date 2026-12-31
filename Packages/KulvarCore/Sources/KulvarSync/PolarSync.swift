import Foundation
import KulvarFIT
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarStats
import KulvarStorage

/// Keeps the local copy up to date with Polar Flow.
///
/// The list comes 90 days at a time and says little. The readings of a day are asked for once, and kept as a FIT file
/// like the ones Garmin gives, so that maps, exports and backups need not know where a session came from.
public struct PolarSync: TrainingSync {
    /// Edits and deletions made in Polar Flow are noticed this far back. Older ones need a full sync.
    static let lookBack: TimeInterval = 30 * 24 * 3600
    static let day: TimeInterval = 24 * 3600
    /// Before Polar's first watch that could be read by a computer.
    static let beginning = Date(timeIntervalSince1970: 1_104_537_600)

    private let client: PolarClient
    private let store: ActivityStore
    private let files: FileArchive
    private let title: @Sendable (_ typeKey: String) -> String

    /// `title` names the sessions that have no name.
    public init(
        client: PolarClient, store: ActivityStore, files: FileArchive, title: @escaping @Sendable (_ typeKey: String) -> String
    ) {
        self.client = client
        self.store = store
        self.files = files
        self.title = title
    }

    public func syncActivities(full: Bool, progress: @Sendable (Int) async -> Void) async throws {
        try await syncActivities(full: full, now: .now, progress: progress)
    }

    func syncActivities(full: Bool = false, now: Date, progress: @Sendable (Int) async -> Void = { _ in }) async throws {
        let sports = try await client.sports()
        let known = try await store.activities()
        let edits = try await store.sourceValues("modified")
        let isFull = try await store.date(for: .lastFullSync) == nil || full
        let last = try await store.date(for: .lastSync) ?? .distantPast
        // A day more at both ends, as the days are those of the person's own clock.
        let first = isFull ? Self.beginning : Self.startOfDay(last.addingTimeInterval(-Self.lookBack - Self.day))
        var end = Self.startOfDay(now.addingTimeInterval(2 * Self.day))
        var seen: Set<Int64> = []
        while end > first {
            try Task.checkCancellation()
            let start = max(end.addingTimeInterval(-Double(PolarClient.longestRange) * Self.day), first)
            let sessions = try await client.sessions(from: start, to: end)
            seen.formUnion(sessions.map(\.activityID))
            // What is known already has more to it than the list says, and must not be overwritten.
            let changed = sessions.filter { full || edits[$0.activityID] != ($0.modified ?? "") }
            try await store.save(try changed.compactMap { session in
                guard let activity = session.activity(sports: sports, title: title) else { return nil }
                return (activity, try Self.json(session, [:]))
            })
            for session in changed { try await store.setFileState(.pending, for: session.activityID) }
            await progress(seen.count)
            end = start
        }
        let missing = Set(known.filter { $0.localStart >= first }.map(\.id)).subtracting(seen)
        // An account that suddenly looks empty is more likely trouble at Polar than a person deleting everything.
        if !seen.isEmpty || !isFull {
            try await store.delete(ids: missing)
            for id in missing { try files.delete(id) }
        }
        try await store.set(now, for: .lastSync)
        if isFull { try await store.set(now, for: .lastFullSync) }
    }

    public func syncDetails(progress: @Sendable (Int, Int) async -> Void) async throws {
        let pending = Set(try await store.pendingFiles())
        guard !pending.isEmpty else { return }
        let sports = try await client.sports()
        let days = Dictionary(grouping: try await store.activities().filter { pending.contains($0.id) }) {
            Self.startOfDay($0.localStart)
        }
        let before = try await store.fileCounts().downloaded
        var done = 0
        for (day, activities) in days.sorted(by: { $0.key > $1.key }) {
            try Task.checkCancellation()
            await progress(before + done, before + pending.count)
            try await readDay(day, sports: sports, wanted: Set(activities.map(\.id)))
            done += activities.count
        }
    }

    public func track(for activity: Activity) async throws -> Track? {
        if files.read(activity.id) == nil, try await store.pendingFiles().contains(activity.id) {
            try await readDay(Self.startOfDay(activity.localStart), sports: try await client.sports(), wanted: [activity.id])
        }
        return try files.read(activity.id).map { try Track(fit: $0) }
    }

    /// Three months at first: every day and night is a request of its own.
    public func syncDays(now: Date) async throws {
        let range = DaySpan.range(since: try await store.date(for: .lastDays), reach: 89, now: now)
        let days = try await client.days(from: range.lowerBound, to: range.upperBound)
        try await store.replaceDays(from: range.lowerBound, with: days)
        try await store.set(now, for: .lastDays)
    }

    public func syncWeights(now: Date) async throws {
        let range = DaySpan.range(since: try await store.date(for: .lastWeights), reach: 719, now: now)
        let weights = try await client.weights(from: range.lowerBound, to: range.upperBound)
        try await store.replaceWeights(from: range.lowerBound, of: .source, with: weights)
        try await store.set(now, for: .lastWeights)
    }

    private func readDay(_ day: Date, sports: [String: String], wanted: Set<Int64>) async throws {
        let sessions = try await client.sessions(from: day, to: day.addingTimeInterval(Self.day), withDetails: true)
        var left = wanted
        for session in sessions where left.contains(session.activityID) {
            guard var activity = session.activity(sports: sports, title: title) else { continue }
            left.remove(activity.id)
            let track = session.track(sport: activity.sport)
            let recording = session.recording
            if activity.averageSpeed == nil, let distance = track?.samples.last?.distance, distance > 0, activity.duration > 0 {
                activity.distance = distance
                activity.averageSpeed = distance / activity.duration
            }
            if activity.elevationGain == 0 { activity.elevationGain = recording.climb ?? 0 }
            try await store.save([(activity, try Self.json(session, recording.garminBests(sport: activity.sport, track: track)))])
            if let track { try files.write(FITWriter.data(for: track), for: activity.id) } else { try files.delete(activity.id) }
            try await store.setFileState(track == nil ? .unavailable : .downloaded, for: activity.id)
        }
        // Gone since it was listed. The next sync takes it out.
        for id in left { try await store.setFileState(.unavailable, for: id) }
    }

    private static func startOfDay(_ date: Date) -> Date { Calendar.training.startOfDay(for: date) }

    private static func json(_ session: PolarSession, _ bests: [String: Double]) throws -> Data {
        var values: [String: Any] = bests
        values["modified"] = session.modified ?? ""
        return try JSONSerialization.data(withJSONObject: values, options: .sortedKeys)
    }
}
