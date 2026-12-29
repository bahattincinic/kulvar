import Foundation
import KulvarGarmin
import KulvarModel
import KulvarStorage
import KulvarSync
import Observation

/// The state every screen shares: who is connected, what has been synced, and the sync itself.
@MainActor @Observable
final class AppModel {
    enum Phase { case loading, needsKey, ready }

    enum SyncStatus: Equatable {
        case idle
        case readingList(count: Int)
        case downloading(done: Int, total: Int)
        case failed(SyncFailure)
    }

    private(set) var phase = Phase.loading
    private(set) var activities: [Activity] = []
    private(set) var syncStatus = SyncStatus.idle
    private(set) var lastSync: Date?
    private(set) var session: Session?

    private let keys: any KeyStore
    private let launch: LaunchOptions
    private var syncTask: Task<Void, Never>?
    private var observation: Task<Void, Never>?

    init(launch: LaunchOptions) {
        self.launch = launch
        keys = launch.usesDemoServer || launch.startsInDemo ? InMemoryKeyStore() : KeychainKeyStore()
    }

    var isDemo: Bool { session?.isDemo ?? false }
    var isSyncing: Bool { syncTask != nil }
    var canSync: Bool { phase == .ready && !isSyncing }

    // MARK: - Connecting

    func start() async {
        guard phase == .loading else { return }
        if launch.startsInDemo { return startDemo() }
        do {
            guard let key = try keys.load() else {
                phase = .needsKey
                return
            }
            open(try makeSession(key: key))
        } catch {
            phase = .needsKey
        }
    }

    /// Checks the key with Garmin before keeping it.
    func connect(key: String) async throws {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = try makeSession(key: key)
        try await session.checkKey()
        try keys.save(key)
        open(session)
    }

    func startDemo() {
        guard let session = try? Session.demo() else { return phase = .needsKey }
        open(session)
    }

    /// Forgets the key and deletes everything stored on this device.
    func disconnect() async throws {
        syncTask?.cancel()
        await syncTask?.value
        observation?.cancel()
        if !isDemo || launch.usesDemoServer { try keys.delete() }
        try await session?.erase()
        session = nil
        activities = []
        lastSync = nil
        syncStatus = .idle
        phase = .needsKey
    }

    private func makeSession(key: String) throws -> Session {
        try launch.usesDemoServer ? .demo(key: key) : .live(key: key)
    }

    private func open(_ session: Session) {
        self.session = session
        observation = Task { [weak self] in
            do {
                self?.lastSync = try await session.store.date(for: .lastSync)
                for try await activities in session.store.activityUpdates() {
                    self?.activities = activities
                    self?.phase = .ready
                }
            } catch {
                self?.syncStatus = .failed(SyncFailure(error))
                self?.phase = .ready
            }
        }
        sync()
    }

    // MARK: - Sync

    func sync(full: Bool = false) {
        guard let session, syncTask == nil else { return }
        syncTask = Task {
            await run(session, full: full)
            syncTask = nil
        }
    }

    func stopSync() { syncTask?.cancel() }

    private func run(_ session: Session, full: Bool) async {
        do {
            syncStatus = .readingList(count: 0)
            _ = try await session.engine.syncActivities(full: full) { [weak self] count in
                await self?.update(.readingList(count: count))
            }
            lastSync = try await session.store.date(for: .lastSync)
            if FilePolicy.current == .all, !session.isDemo {
                try await session.engine.downloadFiles { [weak self] done, total in
                    if total > 0 { await self?.update(.downloading(done: done, total: total)) }
                }
            }
            syncStatus = .idle
        } catch {
            syncStatus = SyncFailure.isCancellation(error) ? .idle : .failed(SyncFailure(error))
        }
    }

    private func update(_ status: SyncStatus) { syncStatus = status }

    func track(for activity: Activity) async throws -> Track? {
        guard let engine = session?.engine else { return nil }
        // Reading and decoding a file takes a moment, so it stays off the main actor.
        return try await Task.detached { try await engine.track(for: activity.id) }.value
    }
}
