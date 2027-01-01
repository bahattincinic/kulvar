import Foundation

/// When the original FIT files are fetched. They hold the maps and charts of each activity.
enum FilePolicy: String, CaseIterable, Identifiable {
    case all, whenOpened

    static let storageKey = "filePolicy"
    static let platformDefault: FilePolicy = {
        #if os(macOS)
            .all
        #else
            .whenOpened
        #endif
    }()

    var id: String { rawValue }

    static func current(in settings: UserDefaults) -> FilePolicy {
        settings.string(forKey: storageKey).flatMap(FilePolicy.init) ?? platformDefault
    }
}
