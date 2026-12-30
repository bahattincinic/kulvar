import Foundation
import KulvarFIT
import KulvarGarmin
import KulvarModel
import KulvarStorage

/// Brings the local copy up to date with Garmin. Every step is saved as it finishes, so an interrupted
/// sync picks up where it stopped.
public struct SyncEngine: Sendable {
    public struct Summary: Equatable, Sendable {
        public var added: Int
        public var removed: Int

        public init(added: Int, removed: Int) {
            self.added = added
            self.removed = removed
        }
    }

    /// Edits and deletions made in Garmin Connect are noticed this far back. Older ones need a full sync.
    static let lookBack: TimeInterval = 30 * 24 * 3600

    private let client: GarminClient
    private let store: ActivityStore
    private let files: FileArchive

    public init(client: GarminClient, store: ActivityStore, files: FileArchive) {
        self.client = client
        self.store = store
        self.files = files
    }

    /// Fetches the activity list. The first sync, and any with `full`, goes through all of history.
    /// `progress` receives the number of activities read so far.
    public func syncActivities(
        full: Bool = false, now: Date = .now, progress: @Sendable (Int) async -> Void = { _ in }
    ) async throws -> Summary {
        let known = try await store.activities()
        let knownIDs = Set(known.map(\.id))
        let lastSync = try await store.date(for: .lastSync)
        let lastFullSync = try await store.date(for: .lastFullSync)
        let isFull = full || lastFullSync == nil
        let cutoff = isFull ? Date.distantPast : (lastSync ?? .distantPast).addingTimeInterval(-Self.lookBack)

        var seen: Set<Int64> = []
        var oldest = Date.distantFuture
        var offset = 0
        var reachedEnd = false
        while !reachedEnd {
            try Task.checkCancellation()
            let page = try await client.activities(start: offset)
            try await store.save(page.map { ($0.activity, $0.json) })
            seen.formUnion(page.map(\.activity.id))
            oldest = min(oldest, page.map(\.activity.start).min() ?? .distantFuture)
            offset += page.count
            await progress(offset)
            if page.count < GarminClient.maximumPageSize {
                reachedEnd = true
                if isFull { oldest = .distantPast }
            } else if page.allSatisfy({ $0.activity.start < cutoff }) {
                reachedEnd = true
            }
        }

        let missing = known.filter { $0.start > oldest && !seen.contains($0.id) }
        let removed = try await removeDeleted(missing.map(\.id))
        try await store.set(now, for: .lastSync)
        if isFull { try await store.set(now, for: .lastFullSync) }
        return Summary(added: seen.subtracting(knownIDs).count, removed: removed)
    }

    /// Pages can shift while they are read, so an activity missing from the list is looked up before it
    /// is deleted here.
    private func removeDeleted(_ candidates: [Int64]) async throws -> Int {
        var deleted: Set<Int64> = []
        for id in candidates where try await !client.activityExists(id) { deleted.insert(id) }
        try await store.delete(ids: deleted)
        for id in deleted { try files.delete(id) }
        return deleted.count
    }

    /// After this many files in a row that Garmin cannot serve, the trouble is not the files.
    static let refusalsInARow = 3

    /// Downloads every file still missing, newest first. `progress` receives (done, total) over all files, so an
    /// interrupted download is seen to go on. It is not called when nothing is missing.
    public func downloadFiles(progress: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws {
        let pending = try await store.pendingFiles()
        guard !pending.isEmpty else { return }
        let before = try await store.fileCounts().downloaded
        var refusals = 0
        for (index, id) in pending.enumerated() {
            try Task.checkCancellation()
            await progress(before + index, before + pending.count)
            do {
                _ = try await downloadFile(id)
                refusals = 0
            } catch is ZipError {
                // One broken archive must not hold up the rest.
                try await store.setFileState(.unavailable, for: id)
            } catch let error as GarminError {
                // Nor must one file Garmin fails to serve. It stays pending, and the next sync asks again.
                guard case .http = error else { throw error }
                refusals += 1
                if refusals == Self.refusalsInARow { throw error }
            }
        }
        await progress(before + pending.count, before + pending.count)
    }

    /// The recorded track, from disk when it is there and from Garmin when it is not.
    /// Nil when the activity has no file.
    public func track(for id: Int64) async throws -> Track? {
        if let data = files.read(id) { return try Track(fit: data) }
        return try await downloadFile(id).map { try Track(fit: $0) }
    }

    private func downloadFile(_ id: Int64) async throws -> Data? {
        guard let data = try await client.fitFile(for: id) else {
            try await store.setFileState(.unavailable, for: id)
            return nil
        }
        try files.write(data, for: id)
        try await store.setFileState(.downloaded, for: id)
        return data
    }
}
