import Foundation
import KulvarModel

/// An activity as Garmin sent it: the fields Kulvar uses, plus the untouched JSON for later features.
public struct GarminActivity: Sendable {
    public var activity: Activity
    public var json: Data

    static func list(from data: Data) throws -> [GarminActivity] {
        guard let items = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw GarminError.unexpectedResponse
        }
        return try items.map { item in
            // Unused personal fields are dropped before anything is stored.
            let kept = item.filter { !$0.key.hasPrefix("owner") && !$0.key.hasPrefix("userRoles") }
            let json = try JSONSerialization.data(withJSONObject: kept, options: .sortedKeys)
            return GarminActivity(
                activity: try JSONDecoder().decode(Payload.self, from: json).activity(from: kept), json: json)
        }
    }

    private struct Payload: Decodable {
        struct ActivityType: Decodable { var typeKey: String }

        var activityId: Int64
        var activityName: String?
        var activityType: ActivityType
        var startTimeGMT: String
        var startTimeLocal: String
        var duration: Double?
        var movingDuration: Double?
        var distance: Double?
        var elevationGain: Double?
        var averageSpeed: Double?
        var averageHR: Double?
        var maxHR: Double?
        var avgPower: Double?
        var normPower: Double?
        var calories: Double?
        var activityTrainingLoad: Double?
        var vO2MaxValue: Double?
        var locationName: String?
        var manualActivity: Bool?

        func activity(from item: [String: Any]) throws -> Activity {
            Activity(
                id: activityId, name: activityName ?? "", typeKey: activityType.typeKey,
                start: try Self.date(startTimeGMT), localStart: try Self.date(startTimeLocal),
                duration: duration ?? 0, movingDuration: movingDuration, distance: distance ?? 0,
                elevationGain: elevationGain ?? 0, averageSpeed: averageSpeed,
                averageHeartRate: averageHR, maxHeartRate: maxHR, averagePower: avgPower,
                normalizedPower: normPower, calories: calories, trainingLoad: activityTrainingLoad,
                vo2Max: vO2MaxValue,
                heartRateZoneSeconds: GarminZones.heartRate(in: item),
                powerZoneSeconds: GarminZones.power(in: item),
                locationName: locationName, isManual: manualActivity ?? false, isRace: GarminEvent.isRace(in: item))
    }

        /// Garmin writes "2026-12-29 08:12:13", without a zone.
        private static func date(_ text: String) throws -> Date {
            let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
                .dateTimeSeparator(.space).time(includingFractionalSeconds: false)
            guard let date = try? style.parse(String(text.replacing("T", with: " ").prefix(19))) else {
                throw GarminError.unexpectedResponse
            }
            return date
        }
    }
}
