import Foundation
import GRDB
import KulvarModel

/// The local SQLite database. It is never put in iCloud: every device fills its own.
public final class ActivityStore: Sendable {
    private let database: any DatabaseWriter

    /// `source` is where the activities come from. Fails with `OtherSource` when those in the file came from elsewhere,
    /// since a sync would delete them or mix the two.
    public init(at url: URL, source: String) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        database = try DatabasePool(path: url.path)
        try Schema.migrator.migrate(database)
        try database.write { db in
            guard let known = try String.fetchOne(db, sql: "SELECT name FROM source") else {
                return try db.execute(sql: "INSERT INTO source (name) VALUES (?)", arguments: [source])
            }
            guard known == source else { throw OtherSource(name: known) }
        }
    }

    public struct OtherSource: Error, Equatable { public var name: String }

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
    public func save(_ records: [ActivityRecord]) async throws {
        try await database.write { db in
            let encoder = JSONEncoder()
            for record in records {
                let id = record.activity.id
                try record.activity.upsert(db)
                try db.execute(
                    sql: """
                        INSERT INTO activitySource (id, json, readings, revision) VALUES (?, ?, ?, ?)
                        ON CONFLICT (id) DO UPDATE
                        SET json = excluded.json, readings = excluded.readings, revision = excluded.revision
                        """,
                    arguments: [
                        id, record.raw ?? Self.noSource, String(decoding: try encoder.encode(record.readings), as: UTF8.self),
                        record.revision,
                    ])
                try db.execute(sql: "DELETE FROM activityBest WHERE id = ?", arguments: [id])
                for best in record.bests {
                    try db.execute(
                        sql: "INSERT OR REPLACE INTO activityBest (id, kind, amount, value) VALUES (?, ?, ?, ?)",
                        arguments: [id, best.kind.rawValue, best.amount, best.value])
                }
            }
        }
    }

    private static let noSource = Data("{}".utf8)

    /// Every activity with all that is known about it, newest first.
    public func records() async throws -> [ActivityRecord] {
        try await database.read { db in
            var bests: [Int64: [Best]] = [:]
            let values = try Row.fetchCursor(db, sql: "SELECT id, kind, amount, value FROM activityBest")
            while let row = try values.next() {
                guard let kind = Best.Kind(rawValue: row["kind"]) else { continue }
                bests[row["id"], default: []].append(Best(kind, row["amount"], row["value"]))
            }
            var records: [Int64: (raw: Data, readings: Readings, revision: String?)] = [:]
            let rows = try Row.fetchCursor(db, sql: "SELECT id, json, readings, revision FROM activitySource")
            while let row = try rows.next() { records[row["id"]] = (row["json"], Self.readings(row["readings"]), row["revision"]) }
            return try Self.fetchAll(db).map { activity in
                let known = records[activity.id]
                return ActivityRecord(
                    activity, raw: known?.raw, bests: bests[activity.id] ?? [], readings: known?.readings ?? Readings(),
                    revision: known?.revision)
            }
        }
    }

    /// What the source said about an activity besides the numbers of the lists.
    public func readings(of id: Int64) async throws -> Readings {
        let text = try await database.read {
            try String.fetchOne($0, sql: "SELECT readings FROM activitySource WHERE id = ?", arguments: [id])
        }
        return Self.readings(text)
    }

    private static func readings(_ text: String?) -> Readings {
        text.flatMap { try? JSONDecoder().decode(Readings.self, from: Data($0.utf8)) } ?? Readings()
    }

    /// The revision of every activity whose source gives them.
    public func revisions() async throws -> [Int64: String] {
        try await database.read { db in
            let rows = try Row.fetchCursor(db, sql: "SELECT id, revision FROM activitySource WHERE revision IS NOT NULL")
            var values: [Int64: String] = [:]
            while let row = try rows.next() { values[row["id"]] = row["revision"] as String? }
            return values
        }
    }

    public func delete(ids: Set<Int64>) async throws {
        _ = try await database.write { try Activity.deleteAll($0, keys: ids) }
    }

    @Sendable private static func fetchAll(_ db: Database) throws -> [Activity] {
        try Activity.order(Column("localStart").desc, Column("id").desc).fetchAll(db)
    }

    /// The best average power held for each duration, in seconds, over a sport's activities in a time range. No file has
    /// to be read for it.
    public func powerBests(_ sport: Sport, durations: [Int], in range: ClosedRange<Date>) async throws -> [Int: Double] {
        try await database.read { db in
            let rows = try Row.fetchCursor(
                db,
                sql: """
                    SELECT amount, MAX(value) AS value FROM activityBest JOIN activity USING (id)
                    WHERE kind = 'power' AND sport = ? AND localStart BETWEEN ? AND ? GROUP BY amount
                    """,
                arguments: [sport.rawValue, range.lowerBound, range.upperBound])
            var bests: [Int: Double] = [:]
            while let row = try rows.next() { if durations.contains(row["amount"]) { bests[row["amount"]] = row["value"] as Double } }
            return bests
        }
    }

    /// The best of each activity in every kind of record that is a part of one.
    public func recordEntries() async throws -> [RecordEntry] {
        struct Key: Hashable { var sport: String, kind: String, amount: Int }
        let kinds = Dictionary(
            uniqueKeysWithValues: RecordKind.all.compactMap { kind in
                kind.best.map { (Key(sport: kind.sport.rawValue, kind: $0.kind.rawValue, amount: $0.amount), kind) }
            })
        return try await database.read { db in
            let rows = try Row.fetchCursor(db, sql: "SELECT id, sport, kind, amount, value FROM activityBest JOIN activity USING (id)")
            var entries: [RecordEntry] = []
            while let row = try rows.next() {
                guard let kind = kinds[Key(sport: row["sport"], kind: row["kind"], amount: row["amount"])] else { continue }
                entries.append(RecordEntry(kind: kind, activityID: row["id"], value: row["value"]))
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
    public func days(from origin: DailyOrigin = .source) async throws -> [DailyHealth] {
        try await database.read { db in
            try DailyHealth.fetchAll(db, sql: "SELECT * FROM dailyHealth WHERE origin = ? ORDER BY day", arguments: [origin.rawValue])
        }
    }

    /// Replaces everything from `first` on, so that what is gone at its origin goes here too.
    public func replaceDays(from first: Date, of origin: DailyOrigin = .source, with days: [DailyHealth]) async throws {
        try await database.write { db in
            try db.execute(sql: "DELETE FROM dailyHealth WHERE origin = ? AND day >= ?", arguments: [origin.rawValue, first])
            for day in days where day.day >= first && !day.isEmpty {
                try db.execute(
                    sql: """
                        INSERT OR REPLACE INTO dailyHealth
                        (origin, day, sleep, deepSleep, lightSleep, remSleep, variability, restingHeartRate, steps)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        origin.rawValue, day.day, day.sleep, day.deepSleep, day.lightSleep, day.remSleep, day.variability,
                        day.restingHeartRate, day.steps,
                    ])
            }
        }
    }

    public func deleteDays(of origin: DailyOrigin) async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM dailyHealth WHERE origin = ?", arguments: [origin.rawValue]) }
        switch origin {
        case .source: try await forget(.lastDays)
        case .appleHealth: for measure in RecoveryMeasure.allCases { try await forget(.health(measure)) }
        }
    }

    /// Oldest first.
    public func weights(from origin: DailyOrigin) async throws -> [BodyWeight] {
        try await database.read { db in
            try Row.fetchAll(
                db, sql: "SELECT day, kilograms FROM bodyWeight WHERE origin = ? ORDER BY day", arguments: [origin.rawValue]
            ).map { BodyWeight(day: $0["day"], kilograms: $0["kilograms"]) }
        }
    }

    public func replaceWeights(from first: Date, of origin: DailyOrigin, with weights: [BodyWeight]) async throws {
        try await database.write { db in
            try db.execute(sql: "DELETE FROM bodyWeight WHERE origin = ? AND day >= ?", arguments: [origin.rawValue, first])
            for weight in weights where weight.day >= first && BodyWeight.plausible.contains(weight.kilograms) {
                try db.execute(
                    sql: "INSERT OR REPLACE INTO bodyWeight (origin, day, kilograms) VALUES (?, ?, ?)",
                    arguments: [origin.rawValue, weight.day, weight.kilograms])
            }
        }
    }

    public func deleteWeights(of origin: DailyOrigin) async throws {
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

    public struct SyncKey: Sendable {
        let rawValue: String

        public static let lastSync = SyncKey(rawValue: "lastSync")
        public static let lastFullSync = SyncKey(rawValue: "lastFullSync")
        public static let lastDays = SyncKey(rawValue: "lastDays")
        public static let lastWeights = SyncKey(rawValue: "lastWeights")
        /// Each measure that is taken from Apple Health has its own, as any of them can be chosen later than the others.
        public static func health(_ measure: RecoveryMeasure) -> SyncKey { SyncKey(rawValue: "lastHealthDays/\(measure.rawValue)") }
    }

    public func forget(_ key: SyncKey) async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM syncState WHERE key = ?", arguments: [key.rawValue]) }
    }

    /// Lets go of the file, so that it can be deleted. Nothing can be read after this.
    public func close() throws { try database.close() }

    /// Empties the database, for signing out.
    public func erase() async throws {
        try await database.write { try $0.execute(sql: "DELETE FROM activity; DELETE FROM dailyHealth; DELETE FROM bodyWeight; DELETE FROM syncState") }
    }
}

// Columns are named after the properties of `Activity`, so the database reads well from outside too.
extension Activity: FetchableRecord, PersistableRecord {
    public static var databaseTableName: String { "activity" }
}

extension DailyHealth: FetchableRecord {}
