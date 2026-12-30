import Foundation
import GRDB
import KulvarModel
import Testing

@testable import KulvarStorage

@Suite struct PowerBestTests {
    @Test func takesTheBestOfTheSportInTheRange() async throws {
        let store = try ActivityStore()
        func entry(_ id: Int64, _ typeKey: String, day: Double, _ json: String) -> (activity: Activity, json: Data) {
            let date = Date(timeIntervalSince1970: day * 86_400)
            return (Activity(id: id, name: "", typeKey: typeKey, start: date, localStart: date, duration: 1), Data(json.utf8))
        }
        try await store.save([
            entry(1, "cycling", day: 10, #"{"maxAvgPower_60": 300}"#), entry(2, "cycling", day: 11, #"{"maxAvgPower_60": 320}"#),
            entry(3, "running", day: 11, #"{"maxAvgPower_60": 500}"#), entry(4, "cycling", day: 90, #"{"maxAvgPower_60": 600}"#),
            entry(5, "cycling", day: 11, #"{"maxAvgPower_60": 700, "excludeFromPowerCurveReports": true}"#),
        ])
        let range = Date(timeIntervalSince1970: 0)...Date(timeIntervalSince1970: 20 * 86_400)
        #expect(try await store.powerBests(.ride, durations: [60, 300], in: range) == [60: 320])
    }

    @Test func readsRecordsOfTheRightSport() async throws {
        let store = try ActivityStore()
        func entry(_ id: Int64, _ typeKey: String, _ json: String) -> (activity: Activity, json: Data) {
            (Activity(id: id, name: "", typeKey: typeKey, start: .now, localStart: .now, duration: 1), Data(json.utf8))
        }
        try await store.save([
            entry(1, "running", #"{"fastestSplit_1000": 251.5, "maxAvgPower_60": 400}"#),
            entry(2, "lap_swimming", #"{"fastestSplit_1000": 1210}"#), entry(3, "strength_training", "{}"),
            entry(4, "cycling", #"{"maxAvgPower_60": 900, "excludeFromPowerCurveReports": true}"#),
        ])
        let entries = try await store.recordEntries().sorted { $0.activityID < $1.activityID }
        #expect(entries == [
            RecordEntry(kind: RecordKind(.run, .time(over: 1000)), activityID: 1, value: 251.5),
            RecordEntry(kind: RecordKind(.swim, .time(over: 1000)), activityID: 2, value: 1210),
        ])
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
