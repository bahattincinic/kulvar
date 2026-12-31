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
                let zones = GarminZones.power(in: item)
                guard !zones.isEmpty else { continue }
                let text = String(decoding: try JSONEncoder().encode(zones), as: UTF8.self)
                try db.execute(
                    sql: "UPDATE activity SET powerZoneSeconds = ? WHERE id = ?", arguments: [text, row["id"] as Int64])
            }
        }
        migrator.registerMigration("v3: yoga, pilates and dance") { db in
            // They were stored as "other" before they became sports of their own.
            for key in try String.fetchAll(db, sql: "SELECT DISTINCT typeKey FROM activity WHERE sport = 'other'") {
                let sport = Sport(garminTypeKey: key)
                guard sport != .other else { continue }
                try db.execute(
                    sql: "UPDATE activity SET sport = ? WHERE sport = 'other' AND typeKey = ?", arguments: [sport.rawValue, key])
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
        return migrator
    }
}
