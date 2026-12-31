import Foundation
import GRDB
import KulvarModel

/// The local SQLite database. It is never put in iCloud: every device fills its own.
public final class ActivityStore: Sendable {
    private let database: any DatabaseWriter

    public init(at url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        database = try DatabasePool(path: url.path)
        try Schema.migrator.migrate(database)
    }

    /// Opens a database that another process may be writing to, without changing it.
    /// Fails when there is none, or when it was last opened by an older version.
    public init(readingAt url: URL) throws {
        var configuration = Configuration()
        configuration.readonly = true
        configuration.busyMode = .timeout(5)
        database = try DatabasePool(path: url.path, configuration: configuration)
        guard try database.read(Schema.migrator.hasCompletedMigrations) else { throw OutdatedDatabase() }
    }

    public struct OutdatedDatabase: Error {}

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

    /// Every activity with what its source sent, newest first.
    public func entries() async throws -> [(activity: Activity, json: Data)] {
        try await database.read { db in
            var sources: [Int64: Data] = [:]
            let rows = try Row.fetchCursor(db, sql: "SELECT id, json FROM activitySource")
            while let row = try rows.next() { sources[row["id"]] = row["json"] as Data }
            return try Self.fetchAll(db).map { ($0, sources[$0.id] ?? Data("{}".utf8)) }
        }
    }

    /// What the source sent about one activity.
    public func source(of id: Int64) async throws -> Data? {
        try await database.read { try Data.fetchOne($0, sql: "SELECT json FROM activitySource WHERE id = ?", arguments: [id]) }
    }

    /// One text value of what the source sent, for every activity that has it.
    public func sourceValues(_ field: String) async throws -> [Int64: String] {
        try await database.read { db in
            let rows = try Row.fetchCursor(
                db, sql: "SELECT id, json_extract(CAST(json AS TEXT), ?) AS value FROM activitySource", arguments: ["$.\(field)"])
            var values: [Int64: String] = [:]
            while let row = try rows.next() { values[row["id"]] = row["value"] as String? }
            return values
        }
    }

    public func delete(ids: Set<Int64>) async throws {
        _ = try await database.write { try Activity.deleteAll($0, keys: ids) }
    }

    @Sendable private static func fetchAll(_ db: Database) throws -> [Activity] {
        try Activity.order(Column("localStart").desc, Column("id").desc).fetchAll(db)
    }

    /// The best average power held for each duration, in seconds, over a sport's activities in a time range.
    /// Garmin works these out for every activity, so no file has to be read.
    public func powerBests(_ sport: Sport, durations: [Int], in range: ClosedRange<Date>) async throws -> [Int: Double] {
        try await database.read { db in
            // One pass over the activities for all durations.
            let columns = durations.map { "MAX(json_extract(CAST(json AS TEXT), '$.maxAvgPower_\($0)'))" }
            let row = try Row.fetchOne(
                db,
                sql: """
                    SELECT \(columns.joined(separator: ", ")) FROM activity JOIN activitySource USING (id)
                    WHERE sport = ? AND localStart BETWEEN ? AND ?
                      AND COALESCE(json_extract(CAST(json AS TEXT), '$.excludeFromPowerCurveReports'), 0) = 0
                    """,
                arguments: [sport.rawValue, range.lowerBound, range.upperBound])
            var bests: [Int: Double] = [:]
            for (index, duration) in durations.enumerated() { bests[duration] = row?[index] as Double? }
            return bests
        }
    }

    /// The records Garmin worked out for each activity, without the ones it was told to leave out.
    public func recordEntries() async throws -> [RecordEntry] {
        let kinds = RecordKind.all.filter { $0.garminField != nil }
        let fields = Array(Set(kinds.compactMap(\.garminField))).sorted()
        return try await database.read { db in
            let columns = fields.map { "json_extract(CAST(json AS TEXT), '$.\($0)') AS \($0)" }
            let rows = try Row.fetchCursor(
                db,
                sql: """
                    SELECT id, sport, json_extract(CAST(json AS TEXT), '$.excludeFromPowerCurveReports') AS excluded,
                      \(columns.joined(separator: ", "))
                    FROM activity JOIN activitySource USING (id) WHERE sport IN ('run', 'ride', 'swim')
                    """)
            var entries: [RecordEntry] = []
            while let row = try rows.next() {
                let isExcluded = (row["excluded"] as Bool?) ?? false
                for kind in kinds where kind.sport.rawValue == row["sport"] as String {
                    if case .power = kind.measure, isExcluded { continue }
                    if let value = row[kind.garminField!] as Double? {
                        entries.append(RecordEntry(kind: kind, activityID: row["id"], value: value))
                    }
                }
            }
            return entries
        }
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

    /// How many files are here and how many are still to come. Activities without a file are in neither.
    public struct FileCounts: Equatable, Sendable {
        public var downloaded: Int
        public var pending: Int
        public var total: Int { downloaded + pending }

        public init(downloaded: Int, pending: Int) {
            self.downloaded = downloaded
            self.pending = pending
        }
    }

    public func fileCounts() async throws -> FileCounts {
        try await database.read { db in
            func count(_ state: FileState) throws -> Int {
                try Int.fetchOne(
                    db, sql: "SELECT COUNT(*) FROM activitySource WHERE fileState = ?", arguments: [state.rawValue]) ?? 0
            }
            return try FileCounts(downloaded: count(.downloaded), pending: count(.pending))
        }
    }

    public func setFileState(_ state: FileState, for id: Int64) async throws {
        try await database.write { db in
            try db.execute(
                sql: "UPDATE activitySource SET fileState = ? WHERE id = ?", arguments: [state.rawValue, id])
        }
    }

    /// Has everything read again.
    public func markFilesPending() async throws {
        try await database.write { try $0.execute(sql: "UPDATE activitySource SET fileState = 'pending'") }
    }

    // MARK: - Days and weights

    /// Oldest first.
    public func days() async throws -> [DailyHealth] {
        try await database.read { try DailyHealth.order(Column("day")).fetchAll($0) }
    }

    /// Replaces everything from `first` on, so that what is gone at the source goes here too.
    public func replaceDays(from first: Date, with days: [DailyHealth]) async throws {
        try await database.write { db in
            try db.execute(sql: "DELETE FROM dailyHealth WHERE day >= ?", arguments: [first])
            for day in days where day.day >= first && !day.isEmpty { try day.upsert(db) }
        }
    }

    public func deleteDays() async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM dailyHealth") }
        try await forget(.lastDays)
    }

    public enum WeightOrigin: String, Sendable {
        /// The account the activities come from.
        case source
        case appleHealth
    }

    /// Oldest first.
    public func weights(from origin: WeightOrigin) async throws -> [BodyWeight] {
        try await database.read { db in
            try Row.fetchAll(
                db, sql: "SELECT day, kilograms FROM bodyWeight WHERE origin = ? ORDER BY day", arguments: [origin.rawValue]
            ).map { BodyWeight(day: $0["day"], kilograms: $0["kilograms"]) }
        }
    }

    public func replaceWeights(from first: Date, of origin: WeightOrigin, with weights: [BodyWeight]) async throws {
        try await database.write { db in
            try db.execute(sql: "DELETE FROM bodyWeight WHERE origin = ? AND day >= ?", arguments: [origin.rawValue, first])
            for weight in weights where weight.day >= first && BodyWeight.plausible.contains(weight.kilograms) {
                try db.execute(
                    sql: "INSERT OR REPLACE INTO bodyWeight (origin, day, kilograms) VALUES (?, ?, ?)",
                    arguments: [origin.rawValue, weight.day, weight.kilograms])
            }
        }
    }

    public func deleteWeights(of origin: WeightOrigin) async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM bodyWeight WHERE origin = ?", arguments: [origin.rawValue]) }
        if origin == .source { try await forget(.lastWeights) }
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

    public enum SyncKey: String, Sendable { case lastSync, lastFullSync, lastDays, lastWeights }

    public func forget(_ key: SyncKey) async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM syncState WHERE key = ?", arguments: [key.rawValue]) }
    }

    /// Empties the database, for signing out.
    public func erase() async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM activity; DELETE FROM dailyHealth; DELETE FROM bodyWeight; DELETE FROM syncState") }
    }
}

// Columns are named after the properties of `Activity`, so the database reads well from outside too.
extension Activity: FetchableRecord, PersistableRecord {
    public static var databaseTableName: String { "activity" }
}

extension DailyHealth: FetchableRecord, PersistableRecord {
    public static var databaseTableName: String { "dailyHealth" }
}
