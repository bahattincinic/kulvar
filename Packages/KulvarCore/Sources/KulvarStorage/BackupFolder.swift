import Foundation
import KulvarModel

/// A folder of the person's choosing that collects every original file under a readable name.
/// Kulvar only ever adds to it: deleting in Garmin or disconnecting leaves it as it is.
public struct BackupFolder: Sendable {
    private let folder: URL

    public init(_ folder: URL) { self.folder = folder }

    /// "2026-12-26 Sella Ronda 123456.fit". The number tells apart two activities of the same name and day.
    public static func fileName(for activity: Activity) -> String {
        let day = activity.localStart.formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines)
        let name = activity.name.components(separatedBy: forbidden).joined(separator: " ")
            .split(separator: " ").joined(separator: " ").prefix(80)
        return [day, String(name), "\(activity.id)"].filter { !$0.isEmpty }.joined(separator: " ") + ".fit"
    }

    /// Copies what is downloaded and not here yet, and returns how many files that was.
    /// Files are recognised by their number, so one renamed later is not copied twice.
    public func add(_ activities: [Activity], from archive: FileArchive) throws -> Int {
        let present = try ids()
        var added = 0
        for activity in activities where !present.contains(activity.id) {
            try Task.checkCancellation()
            guard let data = archive.read(activity.id) else { continue }
            try data.write(to: folder.appending(path: Self.fileName(for: activity)), options: .atomic)
            added += 1
        }
        return added
    }

    /// How many activities are in the folder.
    public func count() throws -> Int { try ids().count }

    private func ids() throws -> Set<Int64> {
        try Set(FileManager.default.contentsOfDirectory(atPath: folder.path).compactMap(Self.id(inFileName:)))
    }

    /// iCloud leaves ".name.fit.icloud" in place of a file it has moved off the disk.
    private static func id(inFileName name: String) -> Int64? {
        var name = name
        if name.hasSuffix(".icloud") { name = String(name.dropLast(7)) }
        guard name.hasSuffix(".fit") else { return nil }
        return name.dropLast(4).split(separator: " ").last.flatMap { Int64($0) }
    }
}
