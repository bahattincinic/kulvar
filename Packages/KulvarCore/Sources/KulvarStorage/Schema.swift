import Foundation
import GRDB
import KulvarModel

enum Schema {
    /// Released migrations are never edited. Change the schema by adding one.
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "activity") { table in
                table.primaryKey("id", .integer)
                table.column("name", .text).notNull()
                table.column("typeKey", .text).notNull()
                table.column("sport", .text).notNull()
                table.column("start", .datetime).notNull()
                table.column("localStart", .datetime).notNull().indexed()
                table.column("duration", .double).notNull()
                table.column("movingDuration", .double)
                table.column("distance", .double).notNull()
                table.column("elevationGain", .double).notNull()
                table.column("averageSpeed", .double)
                table.column("averageHeartRate", .double)
                table.column("maxHeartRate", .double)
                table.column("averagePower", .double)
                table.column("normalizedPower", .double)
                table.column("calories", .double)
                table.column("trainingLoad", .double)
                table.column("vo2Max", .double)
                table.column("heartRateZoneSeconds", .jsonText).notNull()
                table.column("locationName", .text)
                table.column("isManual", .boolean).notNull()
            }
            // What Garmin sent, kept so new features can read old activities without another download.
            try db.create(table: "activitySource") { table in
                table.primaryKey("id", .integer).references("activity", onDelete: .cascade)
                table.column("json", .blob).notNull()
                table.column("fileState", .text).notNull().defaults(to: "pending")
            }
            try db.create(table: "syncState") { table in
                table.primaryKey("key", .text)
                table.column("value", .datetime).notNull()
            }
        }
        migrator.registerMigration("v2: power zones") { db in
            try db.alter(table: "activity") { table in
                table.add(column: "powerZoneSeconds", .jsonText).notNull().defaults(to: "[]")
            }
            let rows = try Row.fetchAll(db, sql: "SELECT id, json FROM activitySource")
            for row in rows {
                guard let item = try? JSONSerialization.jsonObject(with: row["json"] as Data) as? [String: Any]
                else { continue }
                let zones = FormerFields.powerZones(in: item)
                guard !zones.isEmpty else { continue }
                let text = String(decoding: try JSONEncoder().encode(zones), as: UTF8.self)
                try db.execute(
                    sql: "UPDATE activity SET powerZoneSeconds = ? WHERE id = ?", arguments: [text, row["id"] as Int64])
            }
        }
        migrator.registerMigration("v3: yoga, pilates and dance") { db in
            // They were stored as "other" before they became sports of their own.
            for key in try String.fetchAll(db, sql: "SELECT DISTINCT typeKey FROM activity WHERE sport = 'other'") {
                guard let sport = FormerFields.sport(of: key) else { continue }
                try db.execute(
                    sql: "UPDATE activity SET sport = ? WHERE sport = 'other' AND typeKey = ?", arguments: [sport, key])
            }
        }
        migrator.registerMigration("v4: races") { db in
            try db.alter(table: "activity") { $0.add(column: "isRace", .boolean) }
            let ids = try Int64.fetchAll(
                db,
                // Asked of valid JSON only: an error here would keep the app from opening.
                sql: """
                    SELECT id FROM activitySource WHERE CASE WHEN json_valid(CAST(json AS TEXT))
                    THEN json_extract(CAST(json AS TEXT), '$.eventType.typeKey') END = 'race'
                    """)
            for id in ids { try db.execute(sql: "UPDATE activity SET isRace = 1 WHERE id = ?", arguments: [id]) }
        }
        migrator.registerMigration("v5: days and weights") { db in
            try db.create(table: "dailyHealth") { table in
                table.primaryKey("day", .datetime)
                for column in ["sleep", "deepSleep", "lightSleep", "remSleep", "variability", "restingHeartRate", "steps"] {
                    table.column(column, .double)
                }
            }
            // Weights can come from two places at once, and either can be turned off alone.
            try db.create(table: "bodyWeight") { table in
                table.column("origin", .text).notNull()
                table.column("day", .datetime).notNull()
                table.column("kilograms", .double).notNull()
                table.primaryKey(["origin", "day"])
            }
        }
        migrator.registerMigration("v6: bests and readings") { db in
            try db.create(table: "activityBest", options: .withoutRowID) { table in
                table.column("id", .integer).notNull().references("activity", onDelete: .cascade)
                table.column("kind", .text).notNull()
                table.column("amount", .integer).notNull()
                table.column("value", .double).notNull()
                table.primaryKey(["id", "kind", "amount"])
            }
            try db.alter(table: "activitySource") { table in
                table.add(column: "readings", .jsonText).notNull().defaults(to: "{}")
                table.add(column: "revision", .text)
            }
            // They were looked up in what the source sent each time.
            let rows = try Row.fetchCursor(db, sql: "SELECT id, sport, json FROM activity JOIN activitySource USING (id)")
            let encoder = JSONEncoder()
            while let row = try rows.next() {
                let id = row["id"] as Int64
                guard let item = (try? JSONSerialization.jsonObject(with: row["json"] as Data)) as? [String: Any] else { continue }
                for best in FormerFields.bests(in: item) {
                    try db.execute(
                        sql: "INSERT INTO activityBest (id, kind, amount, value) VALUES (?, ?, ?, ?)",
                        arguments: [id, best.kind.rawValue, best.amount, best.value])
                }
                let readings = String(decoding: try encoder.encode(FormerFields.readings(in: item, sport: row["sport"])), as: UTF8.self)
                try db.execute(
                    sql: "UPDATE activitySource SET readings = ?, revision = ? WHERE id = ?",
                    arguments: [readings, item["modified"] as? String, id])
            }
        }
        migrator.registerMigration("v7: source") { db in
            // One row at most. Whose activities these are was only known to the app's settings before.
            try db.create(table: "source") { $0.column("name", .text).notNull() }
            try db.execute(
                sql: """
                    INSERT INTO source (name) SELECT 'garmin' WHERE EXISTS (SELECT 1 FROM activitySource
                    WHERE CASE WHEN json_valid(CAST(json AS TEXT)) THEN json_extract(CAST(json AS TEXT), '$.activityId') END IS NOT NULL)
                    """)
            try db.execute(
                sql: """
                    INSERT INTO source (name) SELECT 'polar' WHERE NOT EXISTS (SELECT 1 FROM source)
                    AND EXISTS (SELECT 1 FROM activitySource WHERE revision IS NOT NULL)
                    """)
        }
        migrator.registerMigration("v8: days of two places") { db in
            let columns = ["sleep", "deepSleep", "lightSleep", "remSleep", "variability", "restingHeartRate", "steps"]
            try db.rename(table: "dailyHealth", to: "formerDailyHealth")
            try db.create(table: "dailyHealth") { table in
                table.column("origin", .text).notNull()
                table.column("day", .datetime).notNull()
                for column in columns { table.column(column, .double) }
                table.primaryKey(["origin", "day"])
            }
            let list = columns.joined(separator: ", ")
            try db.execute(sql: "INSERT INTO dailyHealth (origin, day, \(list)) SELECT 'source', day, \(list) FROM formerDailyHealth")
            try db.drop(table: "formerDailyHealth")
        }
        return migrator
    }
}
