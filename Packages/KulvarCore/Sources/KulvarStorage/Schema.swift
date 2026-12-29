import GRDB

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
        return migrator
    }
}
