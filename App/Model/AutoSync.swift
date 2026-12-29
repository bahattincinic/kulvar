import Foundation

/// Whether Kulvar syncs by itself, and how often.
enum AutoSync {
    static let storageKey = "autoSync"
    static let interval: TimeInterval = 3600

    static var isOn: Bool { UserDefaults.standard.object(forKey: storageKey) as? Bool ?? true }
}
