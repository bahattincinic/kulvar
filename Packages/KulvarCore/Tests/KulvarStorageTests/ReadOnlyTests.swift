import Foundation
import KulvarModel
import KulvarStorage
import Testing

@Suite struct ReadOnlyTests {
    private let file = FileManager.default.temporaryDirectory.appending(path: "kulvar-\(UUID().uuidString)/kulvar.sqlite")

    private func entry(_ id: Int64) -> (activity: Activity, json: Data) {
        (Activity(id: id, name: "Run", typeKey: "running", start: .now, localStart: .now, duration: 60), Data("{}".utf8))
    }

    /// How an assistant sees the database: next to the running app, and after it has closed.
    @Test func readsWhatAnotherConnectionWrites() async throws {
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        #expect(throws: (any Error).self) { try ActivityStore(readingAt: file) }
        var writer: ActivityStore? = try ActivityStore(at: file)
        try await writer?.save([entry(1)])
        let reader = try ActivityStore(readingAt: file)
        #expect(try await reader.activities().count == 1)
        try await writer?.save([entry(2)])
        #expect(try await reader.activities().count == 2)
        await #expect(throws: (any Error).self) { try await reader.save([entry(3)]) }

        writer = nil
        #expect(try await ActivityStore(readingAt: file).activities().count == 2)
    }
}
