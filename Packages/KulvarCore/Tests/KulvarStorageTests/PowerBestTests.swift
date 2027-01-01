import Foundation
import GRDB
import KulvarModel
import Testing

@testable import KulvarStorage

@Suite struct PowerBestTests {
    private func record(_ id: Int64, _ typeKey: String, day: Double, _ bests: Best...) -> ActivityRecord {
        let date = Date(timeIntervalSince1970: day * 86_400)
        return ActivityRecord(Activity(id: id, name: "", typeKey: typeKey, start: date, localStart: date, duration: 1), bests: bests)
    }

    @Test func takesTheBestOfTheSportInTheRange() async throws {
        let store = try ActivityStore()
        try await store.save([
            record(1, "cycling", day: 10, Best(.power, 60, 300)), record(2, "cycling", day: 11, Best(.power, 60, 320), Best(.power, 7, 900)),
            record(3, "running", day: 11, Best(.power, 60, 500)), record(4, "cycling", day: 90, Best(.power, 60, 600)),
        ])
        let range = Date(timeIntervalSince1970: 0)...Date(timeIntervalSince1970: 20 * 86_400)
        #expect(try await store.powerBests(.ride, durations: [60, 300], in: range) == [60: 320])
        // An edit at the source takes the former ones with it.
        try await store.save([record(2, "cycling", day: 11)])
        #expect(try await store.powerBests(.ride, durations: [60, 300], in: range) == [60: 300])
        try await store.delete(ids: [1])
        #expect(try await store.powerBests(.ride, durations: [60, 300], in: range).isEmpty)
    }

    @Test func readsRecordsOfTheRightSport() async throws {
        let store = try ActivityStore()
        try await store.save([
            record(1, "running", day: 1, Best(.time, 1000, 251.5), Best(.power, 60, 400)),
            record(2, "lap_swimming", day: 1, Best(.time, 1000, 1210)), record(3, "strength_training", day: 1),
        ])
        let entries = try await store.recordEntries().sorted { $0.activityID < $1.activityID }
        #expect(
            entries == [
                RecordEntry(kind: RecordKind(.run, .time(over: 1000)), activityID: 1, value: 251.5),
                RecordEntry(kind: RecordKind(.swim, .time(over: 1000)), activityID: 2, value: 1210),
            ])
    }

    /// A database as 0.9.1 left it, with an activity of each source and one that nobody can read.
    @Test func bestsAndReadingsAreTakenFromWhatWasStoredBefore() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "kulvar.sqlite")
        let sources: [(Int, String, String)] = [
            (1, "run", #"{"fastestSplit_1000": 251.5, "maxAvgPower_60": 400, "averageRunningCadenceInStepsPerMinute": 166.4, "avgStrideLength": 110}"#),
            (2, "ride", #"{"maxAvgPower_60": 900, "maxAvgPower_300": 310, "excludeFromPowerCurveReports": true, "trainingStressScore": 80}"#),
            (3, "ride", #"{"maxAvgPower_60": 320, "modified": "2026-03-02T18:31:05"}"#), (4, "run", "not json"), (5, "swim", "{}"),
        ]
        do {
            let database = try DatabaseQueue(path: url.path)
            try Schema.migrator.migrate(database, upTo: "v4: races")
            try await database.write { db in
                for (id, sport, json) in sources {
                    try db.execute(
                        sql: """
                            INSERT INTO activity (id, name, typeKey, sport, start, localStart, duration, distance, elevationGain,
                              heartRateZoneSeconds, isManual) VALUES (?, 'A', 'x', ?, '2026-01-01', '2026-01-01', 1, 1, 1, '[]', 0)
                            """, arguments: [id, sport])
                    try db.execute(
                        sql: "INSERT INTO activitySource (id, json, fileState) VALUES (?, ?, 'downloaded')", arguments: [id, Data(json.utf8)])
                }
            }
        }
        let store = try ActivityStore(at: url, source: "polar")
        let records = Dictionary(uniqueKeysWithValues: try await store.records().map { ($0.activity.id, $0) })
        #expect(records.count == 5)
        #expect(Set(records[1]?.bests ?? []) == [Best(.time, 1000, 251.5), Best(.power, 60, 400)])
        #expect(records[1]?.readings.cadence == 166.4 && records[1]?.readings.strideLength == 1.1)
        #expect(records[2]?.bests == [] && records[2]?.readings.stressScore == 80)
        #expect(records[3]?.revision == "2026-03-02T18:31:05")
        #expect(try await store.revisions() == [3: "2026-03-02T18:31:05"])
        #expect(records[4]?.raw == Data("not json".utf8) && records[4]?.bests == [])
        #expect(try await store.fileCounts() == .init(downloaded: 5, pending: 0))
        #expect(try await store.readings(of: 5) == Readings())
        // Nothing says whose they are, except that Polar's carry a revision.
    }

    @Test func powerZonesAreFilledInForActivitiesSyncedBefore() throws {
        let database = try DatabaseQueue()
        try Schema.migrator.migrate(database, upTo: "v1")
        try database.write { db in
            try db.execute(
                sql: """
                    INSERT INTO activity (id, name, typeKey, sport, start, localStart, duration, distance, elevationGain,
                      heartRateZoneSeconds, isManual) VALUES (1, '', 'cycling', 'ride', '2026-01-01', '2026-01-01', 1, 1, 1, '[]', 0)
                    """)
            try db.execute(
                sql: "INSERT INTO activitySource (id, json) VALUES (1, ?)",
                arguments: [Data(#"{"powerTimeInZone_1": 10, "powerTimeInZone_3": 5}"#.utf8)])
        }
        try Schema.migrator.migrate(database)
        let activity = try database.read { try Activity.fetchOne($0) }
        #expect(activity?.powerZoneSeconds == [10, 0, 5, 0, 0, 0, 0])
    }

    @Test func yogaLeavesOtherWhenTheDatabaseIsOpenedAgain() throws {
        let database = try DatabaseQueue()
        try Schema.migrator.migrate(database, upTo: "v2: power zones")
        try database.write { db in
            for (id, key) in [(1, "yoga"), (2, "pilates"), (3, "dance"), (4, "rowing")] {
                try db.execute(
                    sql: """
                        INSERT INTO activity (id, name, typeKey, sport, start, localStart, duration, distance, elevationGain,
                          heartRateZoneSeconds, isManual) VALUES (?, '', ?, 'other', '2026-01-01', '2026-01-01', 1, 0, 0, '[]', 0)
                        """, arguments: [id, key])
            }
        }
        try Schema.migrator.migrate(database)
        let sports = try database.read { try Activity.fetchAll($0) }.sorted { $0.id < $1.id }.map(\.sport)
        #expect(sports == [.yoga, .pilates, .dance, .other])
    }
}
