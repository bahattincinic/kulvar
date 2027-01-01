import Foundation
import KulvarConnect
import KulvarDemo
import KulvarGarmin
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarStorage
import KulvarSync

/// Where the training comes from. One at a time: Garmin Connect also writes to Apple Health, so with both every
/// session would be there twice.
enum Source: String, CaseIterable, Identifiable, Codable, Sendable {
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

    /// What it tells about each day.
    var measures: Set<RecoveryMeasure> {
        let all = Set(RecoveryMeasure.allCases)
        return self == .polar ? all.subtracting([.restingHeartRate]) : all
    }

    /// Brand names, the same in every language.
    var name: String {
        switch self {
        case .garmin: "Garmin"
        case .health: "Apple Health"
        case .polar: "Polar"
        }
    }
}

/// Everything tied to one connected account. Demo sessions keep nothing after the app closes.
struct Session: Sendable {
    /// The way to a source, once it has answered.
    enum Access: Sendable {
        case garmin(GarminClient)
        case polar(PolarClient)
        case health(any HealthReader)

        var source: Source {
            switch self {
            case .garmin: .garmin
            case .polar: .polar
            case .health: .health
            }
        }
    }

    let isDemo: Bool
    let source: Source
    let store: ActivityStore
    let files: FileArchive
    let engine: any TrainingSync & DailySource

    private init(_ access: Access, isDemo: Bool, store: ActivityStore, files: FileArchive) {
        self.isDemo = isDemo
        source = access.source
        self.store = store
        self.files = files
        engine =
            switch access {
            case .garmin(let client): SyncEngine(client: client, store: store, files: files)
            case .polar(let client): PolarSync(client: client, store: store, files: files) { WorkoutName.of($0) }
            case .health(let reader): HealthSync(reader: reader, store: store) { WorkoutName.of($0.typeKey) }
            }
    }

    /// An account with its files on this device.
    init(_ access: Access, of account: Account, in folders: AccountFolders) throws {
        try folders.keepOutOfBackups()
        self.init(
            access, isDemo: false, store: try ActivityStore(at: folders.database(of: account), source: account.source.rawValue),
            files: try FileArchive(folder: folders.files(of: account)))
    }

    /// Invented training, kept in memory.
    init(demo access: Access = .garmin(demoClient(key: "demo"))) throws {
        self.init(
            access, isDemo: true, store: try ActivityStore(),
            files: try FileArchive(folder: .temporaryDirectory.appending(path: "KulvarDemo-\(UUID().uuidString)")))
    }

    /// The same store and files with other access to the source.
    func with(_ access: Access) -> Session { Session(access, isDemo: isDemo, store: store, files: files) }

    static func demoClient(key: String) -> GarminClient {
        GarminClient(apiKey: key, transport: DemoGarmin(delay: .milliseconds(60)), pacing: .immediate)
    }

    func erase() async throws {
        try await store.erase()
        try files.erase()
    }
}
