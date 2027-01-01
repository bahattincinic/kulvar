import Foundation
import KulvarDemo
import KulvarConnect
import KulvarGarmin
import KulvarHealth
import KulvarPolar
import KulvarStorage
import KulvarSync

/// Where the training comes from. One at a time: Garmin Connect also writes to Apple Health, so with both every
/// session would be there twice.
enum Source: String, CaseIterable, Identifiable {
    case garmin, health, polar

    var id: String { rawValue }

    /// A Mac has no Apple Health data for apps to read.
    static var available: [Source] {
        #if os(iOS)
            allCases
        #else
            [.garmin, .polar]
        #endif
    }

    /// Brand names, the same in every language.
    var name: String {
        switch self {
        case .garmin: "Garmin"
        case .health: "Apple Health"
        case .polar: "Polar"
        }
    }

    private static let storageKey = "source"

    /// Which source other than Garmin was chosen earlier. A Garmin key in the Keychain speaks for itself.
    static var remembered: Source? { UserDefaults.standard.string(forKey: storageKey).flatMap(Source.init) }
    static func remember(_ source: Source?) { UserDefaults.standard.set(source?.rawValue, forKey: storageKey) }
}

/// Everything tied to one connected account. Demo sessions keep nothing after the app closes.
struct Session: Sendable {
    let isDemo: Bool
    let source: Source
    let store: ActivityStore
    let files: FileArchive
    let engine: any TrainingSync & DailySource

    private static let folder = URL.applicationSupportDirectory.appending(path: "Kulvar")
    static let databaseFile = folder.appending(path: "kulvar.sqlite")
    static let filesFolder = folder.appending(path: "FIT")

    static func live(_ client: GarminClient) throws -> Session {
        try keepOutOfBackups(folder)
        return try Session(
            isDemo: false, client: client, store: ActivityStore(at: databaseFile), files: FileArchive(folder: filesFolder))
    }

    #if os(iOS)
        static func health() throws -> Session {
            try keepOutOfBackups(folder)
            return try Session(
                isDemo: false, reader: HealthKitReader(), store: ActivityStore(at: databaseFile),
                files: FileArchive(folder: filesFolder))
        }
    #endif

    static func polar(_ client: PolarClient) throws -> Session {
        try keepOutOfBackups(folder)
        return try Session(
            isDemo: false, client: client, store: ActivityStore(at: databaseFile), files: FileArchive(folder: filesFolder))
    }

    /// The same store and files with other access to Polar.
    func with(_ client: PolarClient) -> Session { Session(isDemo: isDemo, client: client, store: store, files: files) }

    static func demoPolar(_ client: PolarClient) throws -> Session {
        try Session(isDemo: true, client: client, store: ActivityStore(), files: demoFiles())
    }

    static func demo(_ client: GarminClient = demoClient(key: "demo")) throws -> Session {
        try Session(isDemo: true, client: client, store: ActivityStore(), files: demoFiles())
    }

    static func demoHealth() throws -> Session {
        try Session(isDemo: true, reader: DemoHealth(), store: ActivityStore(), files: demoFiles())
    }

    static func demoClient(key: String) -> GarminClient {
        GarminClient(apiKey: key, transport: DemoGarmin(delay: .milliseconds(60)), pacing: .immediate)
    }

    private static func demoFiles() throws -> FileArchive {
        try FileArchive(folder: .temporaryDirectory.appending(path: "KulvarDemo-\(UUID().uuidString)"))
    }

    private init(isDemo: Bool, client: GarminClient, store: ActivityStore, files: FileArchive) throws {
        self.isDemo = isDemo
        source = .garmin
        self.store = store
        self.files = files
        engine = SyncEngine(client: client, store: store, files: files)
    }

    private init(isDemo: Bool, client: PolarClient, store: ActivityStore, files: FileArchive) {
        self.isDemo = isDemo
        source = .polar
        self.store = store
        self.files = files
        engine = PolarSync(client: client, store: store, files: files) { WorkoutName.of($0) }
    }

    private init(isDemo: Bool, reader: any HealthReader, store: ActivityStore, files: FileArchive) throws {
        self.isDemo = isDemo
        source = .health
        self.store = store
        self.files = files
        engine = HealthSync(reader: reader, store: store) { WorkoutName.of($0.typeKey) }
    }

    /// An iPhone's own backup goes to iCloud, where health data has no business. On a Mac the same mark would keep the
    /// folder out of Time Machine.
    private static func keepOutOfBackups(_ folder: URL) throws {
        #if os(iOS)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var folder = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        #endif
    }

    func erase() async throws {
        try await store.erase()
        try files.erase()
    }
}
