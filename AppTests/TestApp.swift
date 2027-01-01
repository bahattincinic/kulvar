import Foundation
import KulvarConnect
import KulvarDemo
import KulvarGarmin
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarStats
import KulvarStorage

@testable import Kulvar

/// A key store that can be locked, as the Keychain of an iPhone is before it was opened.
final class TestKeys: KeyStore, @unchecked Sendable {
    struct Locked: Error {}
    private let lock = NSLock()
    private var key: String?
    private var locked = false
    private var refuses = false

    init(_ key: String? = nil) { self.key = key }
    var isLocked: Bool {
        get { lock.withLock { locked } }
        set { lock.withLock { locked = newValue } }
    }
    var refusesToSave: Bool {
        get { lock.withLock { refuses } }
        set { lock.withLock { refuses = newValue } }
    }
    func load() throws -> String? { try lock.withLock { if locked { throw Locked() } else { key } } }
    func save(_ key: String) throws { try lock.withLock { if locked || refuses { throw Locked() } else { self.key = key } } }
    func delete() throws { try lock.withLock { if locked { throw Locked() } else { key = nil } } }
}

/// Keeps what would have gone to the widgets.
final class TestWidgets: WidgetOutput, @unchecked Sendable {
    private let lock = NSLock()
    private var current: TrainingDigest?
    private var count = 0
    /// Holds up a write, as a slow disk does.
    private let pause: TimeInterval

    init(pause: TimeInterval = 0) { self.pause = pause }
    var digest: TrainingDigest? { lock.withLock { current } }
    var writes: Int { lock.withLock { count } }
    func write(_ digest: TrainingDigest) {
        Thread.sleep(forTimeInterval: pause)
        lock.withLock { (current, count) = (digest, count + 1) }
    }
    func delete() { lock.withLock { current = nil } }
    func announce() {}
}

/// Keeps what could be found in Spotlight.
actor TestSearch: SearchOutput {
    private(set) var activities: Set<Int> = []
    private(set) var races: [String] = []
    private(set) var writes = 0
    func replace(_ activities: [ActivityEntity], _ races: [RaceEntity]) {
        (self.activities, self.races, writes) = (Set(activities.map(\.id)), races.map(\.title), writes + 1)
    }
    func clear() { (activities, races) = ([], []) }
}

/// One person's device: folders, settings and keys of its own, and the demo's servers in place of the real ones. The
/// app can be started on it again and again.
@MainActor
final class TestDevice {
    let folder = URL.temporaryDirectory.appending(path: "KulvarTests-\(UUID().uuidString)")
    private let suite = "KulvarTests-\(UUID().uuidString)"
    let garminKeys = TestKeys()
    let polarKeys = TestKeys()
    let widgets: TestWidgets
    /// As on an iPhone.
    var hasHealth = false
    let search = TestSearch()
    var place: PersonalPlace { PersonalPlace(settings: UserDefaults(suiteName: suite)!, folder: folder) }
    var accounts: AccountFolders { AccountFolders(place) }

    init(widgets: TestWidgets = TestWidgets()) { self.widgets = widgets }

    func cleanUp() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    func makeApp(delay: Duration = .zero) -> AppContainer {
        var health: (@Sendable () -> any HealthReader)?
        if hasHealth { health = { DemoHealth() } }
        return AppContainer(
            Dependencies(
                launch: LaunchOptions(usesDemoServer: false, startsInDemo: false, usesDemoCloud: false, showsDemoBody: false),
                place: place, accounts: accounts, garminKeys: garminKeys, polarKeys: PolarKeys(polarKeys),
                garmin: { GarminClient(apiKey: $0, transport: DemoGarmin(delay: delay), pacing: .immediate) },
                polar: { PolarClient($0, keys: $1, transport: DemoPolar(delay: delay), pacing: .immediate) },
                health: health, widgets: widgets, reminders: nil,
                cloud: .folder(folder.appending(path: "Cloud")), search: search))
    }

    /// An app that is connected and has synced its list.
    func connectedApp() async throws -> AppContainer {
        let app = makeApp()
        // Files take a while and matter to none of the tests.
        place.settings.set(FilePolicy.whenOpened.rawValue, forKey: FilePolicy.storageKey)
        try await app.sessions.connect(key: "right-key")
        await app.sync.finish()
        try await until { !app.training.activities.isEmpty && app.sessions.phase == .ready }
        return app
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: path).path) }
    var accountFolders: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Accounts").path)) ?? []
    }
}

extension SessionStore {
    /// Says yes on Polar's page.
    func connectPolarAtOnce() async throws {
        try await connectPolar(clientID: "client", secret: "right-key") { page in
            let state = URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "state" }
            return PolarSignIn.redirectURL.appending(queryItems: [state!, URLQueryItem(name: "code", value: DemoPolar.code)])
        }
    }
}

struct TookTooLong: Error {}

/// Waits for something that happens by itself a moment later.
@MainActor func until(_ isTrue: () -> Bool) async throws {
    for _ in 0..<1000 {
        if isTrue() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    throw TookTooLong()
}
