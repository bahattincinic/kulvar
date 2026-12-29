import Foundation
import GRDB
import KulvarModel

/// The local SQLite database. It is never put in iCloud: every device fills its own from Garmin.
public final class ActivityStore: Sendable {
    private let database: any DatabaseWriter

    public init(at url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        database = try DatabasePool(path: url.path)
        try Schema.migrator.migrate(database)
    }

    /// An empty database that lives in memory only.
    public init() throws {
        database = try DatabaseQueue()
        try Schema.migrator.migrate(database)
    }

    // MARK: - Activities

    /// Every activity, newest first, now and after each change.
    public func activityUpdates() -> AsyncThrowingStream<[Activity], any Error> {
        let database = database
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let updates = ValueObservation.tracking(Self.fetchAll).removeDuplicates().values(in: database)
                    for try await activities in updates { continuation.yield(activities) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func activities() async throws -> [Activity] { try await database.read(Self.fetchAll) }

    /// Inserts or updates. What is known about an activity's file is kept.
    public func save(_ entries: [(activity: Activity, json: Data)]) async throws {
        try await database.write { db in
            for entry in entries {
                try entry.activity.upsert(db)
                try db.execute(
                    sql: """
                        INSERT INTO activitySource (id, json) VALUES (?, ?)
                        ON CONFLICT (id) DO UPDATE SET json = excluded.json
                        """,
                    arguments: [entry.activity.id, entry.json])
            }
        }
    }

    public func delete(ids: Set<Int64>) async throws {
        _ = try await database.write { try Activity.deleteAll($0, keys: ids) }
    }

    @Sendable private static func fetchAll(_ db: Database) throws -> [Activity] {
        try Activity.order(Column("localStart").desc, Column("id").desc).fetchAll(db)
    }

    // MARK: - Files

    public enum FileState: String, Sendable { case pending, downloaded, unavailable }

    /// Activities whose file has not been asked for yet, newest first.
    public func pendingFiles() async throws -> [Int64] {
        try await database.read { db in
            try Int64.fetchAll(
                db,
                sql: """
                    SELECT id FROM activity JOIN activitySource USING (id)
                    WHERE fileState = 'pending' ORDER BY localStart DESC
                    """)
        }
    }

    public func setFileState(_ state: FileState, for id: Int64) async throws {
        try await database.write { db in
            try db.execute(
                sql: "UPDATE activitySource SET fileState = ? WHERE id = ?", arguments: [state.rawValue, id])
        }
    }

    // MARK: - Sync bookkeeping

    public func date(for key: SyncKey) async throws -> Date? {
        try await database.read { db in
            try Date.fetchOne(db, sql: "SELECT value FROM syncState WHERE key = ?", arguments: [key.rawValue])
        }
    }

    public func set(_ date: Date, for key: SyncKey) async throws {
        try await database.write { db in
            try db.execute(
                sql: "INSERT OR REPLACE INTO syncState (key, value) VALUES (?, ?)",
                arguments: [key.rawValue, date])
        }
    }

    public enum SyncKey: String, Sendable { case lastSync, lastFullSync }

    /// Empties the database, for signing out.
    public func erase() async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM activity; DELETE FROM syncState") }
    }
}

// Columns are named after the properties of `Activity`, so the database reads well from outside too.
extension Activity: FetchableRecord, PersistableRecord {
    public static var databaseTableName: String { "activity" }
}
