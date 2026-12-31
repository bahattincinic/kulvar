/// Garmin numbers its zones in separate fields: `hrTimeInZone_1`, `hrTimeInZone_2` and so on.
public enum GarminZones {
    public static func heartRate(in item: [String: Any]) -> [Double] { seconds("hrTimeInZone_", 5, in: item) }
    public static func power(in item: [String: Any]) -> [Double] { seconds("powerTimeInZone_", 7, in: item) }

    /// Seconds in each zone, or empty when the activity has none.
    private static func seconds(_ prefix: String, _ count: Int, in item: [String: Any]) -> [Double] {
        let values = (1...count).map { item["\(prefix)\($0)"] as? Double }
        return values.contains { $0 != nil } ? values.map { $0 ?? 0 } : []
    }
}

/// Garmin has a kind of event for each activity, such as "training", "race" or "uncategorized".
public enum GarminEvent {
    /// Nil rather than false, since most people never fill it in.
    public static func isRace(in item: [String: Any]) -> Bool? {
        (item["eventType"] as? [String: Any])?["typeKey"] as? String == "race" ? true : nil
    }
}
