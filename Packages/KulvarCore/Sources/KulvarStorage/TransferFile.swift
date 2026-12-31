import Foundation
import KulvarFIT
import KulvarModel

/// One file that carries everything to another device, or keeps it. A ZIP inside, so it can be opened without Kulvar.
public enum TransferFile {
    public static let fileExtension = "kulvarbackup"
    private static let format = 1

    public struct Contents: Codable, Equatable, Sendable {
        /// Raised when older versions could no longer make sense of the file.
        public private(set) var format = TransferFile.format
        public var made: Date
        /// What was made by hand, as in a `Ledger`.
        public var items: [String: String]
        /// Where the activities came from. Nil when there are none in the file.
        public var source: String?
        public var activityCount: Int

        public init(made: Date, items: [String: String], source: String? = nil) {
            self.made = made
            self.items = items
            self.source = source
            activityCount = 0
        }
    }

    public enum Failure: Error, Equatable { case unreadable, tooNew }

    private struct StoredActivity: Codable {
        var activity: Activity
        var json: Data
    }

    private static let contentsName = "kulvar.json"
    private static let activitiesName = "activities.json"
    private static func fileName(_ id: Int64) -> String { "files/\(id).fit" }

    /// `progress` receives how many files are in it so far, and how many there will be.
    public static func write(
        _ contents: Contents, activities: (store: ActivityStore, files: FileArchive)? = nil, to url: URL,
        progress: @Sendable (Int, Int) async -> Void = { _, _ in }
    ) async throws {
        var contents = contents
        let entries = try await activities?.store.entries() ?? []
        contents.activityCount = entries.count
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        var zip = ZipWriter { try handle.write(contentsOf: $0) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try zip.add(try encoder.encode(contents), as: contentsName, compressed: true)
        if let activities {
            let list = entries.map { StoredActivity(activity: $0.activity, json: $0.json) }
            try zip.add(try encoder.encode(list), as: activitiesName, compressed: true)
            for (index, entry) in entries.enumerated() {
                try Task.checkCancellation()
                if index.isMultiple(of: 50) { await progress(index, entries.count) }
                if let data = activities.files.read(entry.activity.id) { try zip.add(data, as: fileName(entry.activity.id)) }
            }
        }
        try zip.finish()
    }

    public static func read(_ url: URL) throws -> Contents { try open(url).contents }

    private static func open(_ url: URL) throws -> (zip: ZipReader, contents: Contents) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), let zip = try? ZipReader(data),
            let json = try? zip.read(contentsName)
        else { throw Failure.unreadable }
        struct Version: Decodable { var format: Int }
        guard let version = try? JSONDecoder().decode(Version.self, from: json) else { throw Failure.unreadable }
        guard version.format <= format else { throw Failure.tooNew }
        guard let contents = try? JSONDecoder().decode(Contents.self, from: json) else { throw Failure.unreadable }
        return (zip, contents)
    }

    /// Adds the activities of the file that are not here yet, and the recordings that are missing. What is here already
    /// is at least as new, so it stays. Returns how many activities are new.
    public static func addActivities(
        from url: URL, to store: ActivityStore, _ files: FileArchive, progress: @Sendable (Int, Int) async -> Void = { _, _ in }
    ) async throws -> Int {
        let zip = try open(url).zip
        guard let json = try zip.read(activitiesName) else { return 0 }
        guard let list = try? JSONDecoder().decode([StoredActivity].self, from: json) else { throw Failure.unreadable }
        let known = Set(try await store.activities().map(\.id))
        let new = list.filter { !known.contains($0.activity.id) }
        try await store.save(new.map { ($0.activity, $0.json) })
        for (index, entry) in list.enumerated() {
            try Task.checkCancellation()
            if index.isMultiple(of: 50) { await progress(index, list.count) }
            let id = entry.activity.id
            guard !files.contains(id), let data = try zip.read(fileName(id)) else { continue }
            try files.write(data, for: id)
            try await store.setFileState(.downloaded, for: id)
        }
        return new.count
    }
}
