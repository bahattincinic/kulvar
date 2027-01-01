import Foundation

/// One JSON file with what a person made by hand. It lies beside the accounts and outlives them.
@MainActor
final class SavedFile<Value: Codable> {
    private let url: URL
    /// The file is there and cannot even be opened, as on a locked iPhone. Writing would replace it unseen.
    private var isBlocked = false
    /// Whether a file was there and could be read. Without that an item that is missing was not deleted.
    private(set) var isIntact = false

    init(name: String, in folder: URL) { url = folder.appending(path: name) }

    /// Nil without a file, or with one that cannot be read.
    func read() -> Value? {
        (isBlocked, isIntact) = (false, false)
        let data: Data
        do { data = try Data(contentsOf: url) } catch CocoaError.fileReadNoSuchFile { return nil } catch {
            isBlocked = true
            return nil
        }
        do {
            let value = try JSONDecoder().decode(Value.self, from: data)
            isIntact = true
            return value
        } catch {
            isBlocked = !putAside()
            return nil
        }
    }

    /// Says whether it worked.
    func write(_ value: Value) -> Bool {
        do {
            let data = try JSONEncoder().encode(value)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if isBlocked {
                guard putAside() else { return false }
                isBlocked = false
            }
            try data.write(to: url, options: .atomic)
            isIntact = true
            return true
        } catch {
            return false
        }
    }

    /// Keeps a file that cannot be read, so that the next change does not overwrite it.
    private func putAside() -> Bool {
        let name = "unreadable-\(Int(Date.now.timeIntervalSince1970))-\(UUID().uuidString.prefix(4))"
        return (try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension(name))) != nil
    }
}
