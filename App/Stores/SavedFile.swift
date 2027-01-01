import Foundation

/// One JSON file with what a person made by hand. It lies beside the database and outlives it.
struct SavedFile: Sendable {
    var name: String

    private var url: URL { URL.applicationSupportDirectory.appending(path: "Kulvar/\(name)") }

    /// Nil without a file. One that cannot be read is kept aside, so that the next change does not overwrite it, and
    /// `isBroken` says so.
    func read<Value: Decodable>(_ type: Value.Type, isBroken: inout Bool) -> Value? {
        isBroken = false
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            isBroken = true
            try? FileManager.default.moveItem(
                at: url, to: url.appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970))"))
            return nil
        }
    }

    /// Says whether it worked.
    func write(_ value: some Encodable) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
