import Foundation
import KulvarDemo
import KulvarGarmin
import KulvarStorage
import KulvarSync

/// Everything tied to one connected account. Demo sessions keep nothing after the app closes.
struct Session: Sendable {
    let isDemo: Bool
    let store: ActivityStore
    let files: FileArchive
    let engine: SyncEngine
    private let client: GarminClient

    private static let folder = URL.applicationSupportDirectory.appending(path: "Kulvar")
    static let databaseFile = folder.appending(path: "kulvar.sqlite")
    static let filesFolder = folder.appending(path: "FIT")

    static func live(key: String) throws -> Session {
        return try Session(
            isDemo: false, client: GarminClient(apiKey: key, transport: URLSessionTransport()),
            store: ActivityStore(at: databaseFile),
            files: FileArchive(folder: filesFolder))
    }

    static func demo(key: String = "demo") throws -> Session {
        let folder = URL.temporaryDirectory.appending(path: "KulvarDemo-\(UUID().uuidString)")
        return try Session(
            isDemo: true,
            client: GarminClient(apiKey: key, transport: DemoGarmin(delay: .milliseconds(60)), pacing: .immediate),
            store: ActivityStore(), files: FileArchive(folder: folder))
    }

    private init(isDemo: Bool, client: GarminClient, store: ActivityStore, files: FileArchive) throws {
        self.isDemo = isDemo
        self.client = client
        self.store = store
        self.files = files
        engine = SyncEngine(client: client, store: store, files: files)
    }

    func checkKey() async throws { try await client.checkKey() }

    func erase() async throws {
        try await store.erase()
        try files.erase()
    }
}
