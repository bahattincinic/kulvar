import Foundation
import KulvarModel

/// How activities were stored before version 6: in the fields Garmin sends, whatever their source. Only migrations read
/// them, so this stays as it is when Garmin or Kulvar's own types change.
enum FormerFields {
    static func powerZones(in item: [String: Any]) -> [Double] {
        let values = (1...7).map { item["powerTimeInZone_\($0)"] as? Double }
        return values.contains { $0 != nil } ? values.map { $0 ?? 0 } : []
    }

    /// The sports that were "other" before version 3.
    static func sport(of typeKey: String) -> String? {
        if typeKey.contains("yoga") { return "yoga" }
        if typeKey.contains("pilates") { return "pilates" }
        return typeKey.contains("danc") || typeKey.contains("ballet") ? "dance" : nil
    }

    static func bests(in item: [String: Any]) -> [Best] {
        let isLeftOut = item["excludeFromPowerCurveReports"] as? Bool ?? false
        return item.compactMap { key, value in
            guard let value = value as? Double, value > 0 else { return nil }
            func amount(_ prefix: String) -> Int? { key.hasPrefix(prefix) ? Int(key.dropFirst(prefix.count)) : nil }
            if let metres = amount("fastestSplit_") { return Best(.time, metres, value) }
            if !isLeftOut, let seconds = amount("maxAvgPower_") { return Best(.power, seconds, value) }
            return nil
        }
    }

    static func readings(in item: [String: Any], sport: String) -> Readings {
        var all = Readings()
        /// Garmin writes zero where it knows nothing.
        func value(_ key: String) -> Double? { (item[key] as? Double).flatMap { $0 > 0 ? $0 : nil } }
        switch sport {
        case "run", "walk":
            all.cadence = value("averageRunningCadenceInStepsPerMinute")
            all.maxCadence = value("maxRunningCadenceInStepsPerMinute")
            all.strideLength = value("avgStrideLength").map { $0 / 100 }
            all.groundContact = value("avgGroundContactTime")
            all.contactBalance = value("avgGroundContactBalance").map { $0 / 100 }
            all.verticalOscillation = value("avgVerticalOscillation")
            all.verticalRatio = value("avgVerticalRatio").map { $0 / 100 }
            all.flatSpeed = value("avgGradeAdjustedSpeed")
        case "ride":
            all.cadence = value("averageBikingCadenceInRevPerMinute")
            all.maxCadence = value("maxBikingCadenceInRevPerMinute")
            all.stressScore = value("trainingStressScore")
            all.intensity = value("intensityFactor")
        case "swim":
            all.cadence = value("averageSwimCadenceInStrokesPerMinute")
            all.swolf = value("averageSwolf")
            all.strokesPerLength = value("avgStrokes")
            all.strokeDistance = value("avgStrokeDistance").map { $0 / 100 }
            all.poolLength = value("poolLength").map { $0 / 100 }
        case "strength":
            all.sets = value("totalSets").map { Int($0) }
            all.repetitions = value("totalReps").map { Int($0) }
        default: break
        }
        all.maxPower = value("maxPower")
        all.aerobicEffect = value("aerobicTrainingEffect")
        all.anaerobicEffect = value("anaerobicTrainingEffect")
        all.benefit = item["trainingEffectLabel"] as? String
        all.respiration = value("avgRespirationRate")
        // Zero degrees is a temperature.
        if let low = item["minTemperature"] as? Double, let high = item["maxTemperature"] as? Double, low <= high {
            all.temperature = low...high
        }
        return all
    }
}
