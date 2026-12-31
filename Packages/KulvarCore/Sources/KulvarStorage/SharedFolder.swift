import Foundation

/// A folder that something else copies between devices, such as iCloud. Every device writes one file, its own, and
/// reads those of the others. So no file is ever written from two sides.
public struct SharedFolder: Sendable {
    public static let fileExtension = "kulvarsync"

    private let folder: URL
    private let device: UUID

    public init(_ folder: URL, device: UUID) {
        self.folder = folder
        self.device = device
    }

    private var ownFile: URL { folder.appending(path: "\(device.uuidString).\(Self.fileExtension)") }

    public struct Contents: Sendable {
        public var ledgers: [Ledger] = []
        /// Files that are known but not on this device yet. They were asked for.
        public var missing = 0
    }

    /// What the other devices wrote. A file that cannot be read is passed over: a newer version may have written it.
    public func read() throws -> Contents {
        var contents = Contents()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for url in try files() where url.lastPathComponent != ownFile.lastPathComponent {
            let status = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus
            if let status, status != .current { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
            // An older copy is of use until the new one is here.
            if status == .notDownloaded {
                contents.missing += 1
            } else if let ledger = try? coordinated(url, { try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: $0)) }) {
                contents.ledgers.append(ledger)
            }
        }
        return contents
    }

    public func write(_ ledger: Ledger) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(ledger)
        try coordinated(ownFile, writing: true) { url in
            // Every write is uploaded, so there is none without a change.
            if (try? Data(contentsOf: url)) != data { try data.write(to: url, options: .atomic) }
        }
    }

    /// Takes away what every device wrote.
    public func erase() throws {
        for url in try files() { try coordinated(url, writing: true) { try FileManager.default.removeItem(at: $0) } }
    }

    private func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == Self.fileExtension }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func coordinated<Value>(_ url: URL, writing: Bool = false, _ body: (URL) throws -> Value) throws -> Value {
        var refusal: NSError?
        var result: Result<Value, any Error>?
        let coordinator = NSFileCoordinator()
        if writing {
            coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &refusal) { url in result = Result { try body(url) } }
        } else {
            coordinator.coordinate(readingItemAt: url, error: &refusal) { url in result = Result { try body(url) } }
        }
        if let refusal { throw refusal }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }
}
