import Foundation
import KulvarModel

/// Garmin numbers its zones in separate fields: `hrTimeInZone_1`, `hrTimeInZone_2` and so on.
enum GarminZones {
    static func heartRate(in item: [String: Any]) -> [Double] { seconds("hrTimeInZone_", 5, in: item) }
    static func power(in item: [String: Any]) -> [Double] { seconds("powerTimeInZone_", 7, in: item) }

    /// Seconds in each zone, or empty when the activity has none.
    private static func seconds(_ prefix: String, _ count: Int, in item: [String: Any]) -> [Double] {
        let values = (1...count).map { item["\(prefix)\($0)"] as? Double }
        return values.contains { $0 != nil } ? values.map { $0 ?? 0 } : []
    }
}

/// Garmin has a kind of event for each activity, such as "training", "race" or "uncategorized".
enum GarminEvent {
    /// Nil rather than false, since most people never fill it in.
    static func isRace(in item: [String: Any]) -> Bool? {
        (item["eventType"] as? [String: Any])?["typeKey"] as? String == "race" ? true : nil
    }
}

/// Garmin works out the best times and powers of every activity, each in a field of its own.
enum GarminBests {
    static func all(in item: [String: Any]) -> [Best] {
        // People can keep an activity with a broken power meter out of their records.
        let isLeftOut = item["excludeFromPowerCurveReports"] as? Bool ?? false
        return item.compactMap { key, value in
            guard let value = value as? Double, value > 0 else { return nil }
            func amount(_ prefix: String) -> Int? { key.hasPrefix(prefix) ? Int(key.dropFirst(prefix.count)) : nil }
            if let metres = amount("fastestSplit_") { return Best(.time, metres, value) }
            if !isLeftOut, let seconds = amount("maxAvgPower_") { return Best(.power, seconds, value) }
            return nil
        }
    }
}

extension Readings {
    init(garmin item: [String: Any], sport: Sport) {
        self.init()
        /// Garmin writes zero where it knows nothing.
        func value(_ key: String) -> Double? { (item[key] as? Double).flatMap { $0 > 0 ? $0 : nil } }
        switch sport {
        case .run, .walk:
            cadence = value("averageRunningCadenceInStepsPerMinute")
            maxCadence = value("maxRunningCadenceInStepsPerMinute")
            strideLength = value("avgStrideLength").map { $0 / 100 }
            groundContact = value("avgGroundContactTime")
            contactBalance = value("avgGroundContactBalance").map { $0 / 100 }
            verticalOscillation = value("avgVerticalOscillation")
            verticalRatio = value("avgVerticalRatio").map { $0 / 100 }
            flatSpeed = value("avgGradeAdjustedSpeed")
        case .ride:
            cadence = value("averageBikingCadenceInRevPerMinute")
            maxCadence = value("maxBikingCadenceInRevPerMinute")
            stressScore = value("trainingStressScore")
            intensity = value("intensityFactor")
        case .swim:
            cadence = value("averageSwimCadenceInStrokesPerMinute")
            swolf = value("averageSwolf")
            strokesPerLength = value("avgStrokes")
            strokeDistance = value("avgStrokeDistance").map { $0 / 100 }
            poolLength = value("poolLength").map { $0 / 100 }
        case .strength:
            sets = value("totalSets").map { Int($0) }
            repetitions = value("totalReps").map { Int($0) }
        default: break
        }
        maxPower = value("maxPower")
        aerobicEffect = value("aerobicTrainingEffect")
        anaerobicEffect = value("anaerobicTrainingEffect")
        benefit = item["trainingEffectLabel"] as? String
        respiration = value("avgRespirationRate")
        // Zero degrees is a temperature.
        if let low = item["minTemperature"] as? Double, let high = item["maxTemperature"] as? Double, low <= high {
            temperature = low...high
        }
    }
}
