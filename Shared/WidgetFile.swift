import Foundation
import KulvarStats

/// The one file the app writes for its widgets to read.
///
/// On the iPhone and the watch it is in the app group, each with its own. An app group on the Mac needs a paid Apple account, so there it is a folder
/// outside both sandboxes that each is allowed to use. The names and places of activities are left
/// out of it for that reason.
enum WidgetFile {
    static let scheme = "kulvar"

    static var url: URL? {
        #if os(macOS)
            // Inside the sandbox every other way to ask gives the sandbox's own folder.
            guard let home = getpwuid(getuid())?.pointee.pw_dir else { return nil }
            let folder = URL(filePath: String(cString: home)).appending(path: "Library/Application Support/Kulvar Widgets")
        #else
            guard let group = Bundle.main.object(forInfoDictionaryKey: "KulvarAppGroup") as? String,
                let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
            else { return nil }
        #endif
        return folder.appending(path: "digest.json")
    }

    static func read() -> TrainingDigest? {
        url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(TrainingDigest.self, from: $0) }
    }

    static func write(_ digest: TrainingDigest) throws {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(digest).write(to: url, options: .atomic)
        #if os(iOS)
            // Totals of health data stay out of the iPhone's iCloud backup like the rest. Every write is a new file.
            var file = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try file.setResourceValues(values)
        #endif
    }

    static func delete() { if let url { try? FileManager.default.removeItem(at: url) } }
}
