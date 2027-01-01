import Foundation

/// The original FIT files, one per activity, in a plain folder.
public struct FileArchive: Sendable {
    private let folder: URL

    public init(folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.folder = folder
    }

    /// For reading only. A folder that is not there stays away, and looks empty.
    public init(readingAt folder: URL) { self.folder = folder }

    private func url(_ id: Int64) -> URL { folder.appending(path: "\(id).fit") }

    public func contains(_ id: Int64) -> Bool { FileManager.default.fileExists(atPath: url(id).path) }
    public func read(_ id: Int64) -> Data? { try? Data(contentsOf: url(id)) }
    public func write(_ data: Data, for id: Int64) throws { try data.write(to: url(id), options: .atomic) }

    public func delete(_ id: Int64) throws {
        do { try FileManager.default.removeItem(at: url(id)) } catch CocoaError.fileNoSuchFile {}
    }

    public func erase() throws {
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where file.pathExtension == "fit" {
            try FileManager.default.removeItem(at: file)
        }
    }
}
