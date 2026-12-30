import Foundation
import KulvarModel

/// Names for workouts that have none of their own, as all in Apple Health and some in Polar Flow.
enum WorkoutName {
    static func of(_ typeKey: String) -> String {
        let name: LocalizedStringResource =
            switch typeKey {
            case "running": "Outdoor run"
            case "treadmill_running": "Indoor run"
            case "cycling": "Outdoor ride"
            case "indoor_cycling": "Indoor ride"
            case "lap_swimming": "Pool swim"
            case "open_water_swimming": "Open water swim"
            case "hiking": "Hike"
            case "yoga": "Yoga"
            case "pilates": "Pilates"
            case "core_training": "Core training"
            case "hiit": "Interval training"
            case "rowing": "Rowing"
            case "elliptical": "Elliptical"
            case "stair_climbing": "Stair climbing"
            case "cross_country_skiing": "Cross-country skiing"
            case "downhill_skiing": "Skiing"
            case "snowboarding": "Snowboarding"
            case "soccer": "Football"
            case "basketball": "Basketball"
            case "tennis": "Tennis"
            case "dance": "Dance"
            default: Sport(garminTypeKey: typeKey).title
            }
        return String(localized: name)
    }
}
