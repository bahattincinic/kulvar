import Foundation

/// Whether Kulvar syncs by itself, and how often.
enum AutoSync {
    static let storageKey = "autoSync"
    static let interval: TimeInterval = 3600
    /// Apple Health is on the iPhone itself, so asking it more often costs nothing.
    static let healthInterval: TimeInterval = 300

    /// How soon to go on after a sync that failed. Nil when only the person can help.
    static func pause(after failure: SyncFailure) -> TimeInterval? {
        switch failure {
        case .invalidKey: nil
        case .offline: 60
        case .rateLimited: 900
        case .other: interval
        }
    }

    static func isOn(in settings: UserDefaults = .standard) -> Bool { settings.object(forKey: storageKey) as? Bool ?? true }
}
