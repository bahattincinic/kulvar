import Foundation
import KulvarHealth
import KulvarStorage
import Observation

/// Runs the sync, and says how far it is.
@MainActor @Observable
final class SyncCoordinator {
    enum Status: Equatable {
        case idle
        case readingList(count: Int)
        case downloading(done: Int, total: Int)
        case readingDetails(done: Int, total: Int)
        case failed(SyncFailure)
    }

    private(set) var status = Status.idle
    private(set) var lastSync: Date?
    /// How far the download of maps and charts is, when it is not done and will go on.
    private(set) var unfinishedFiles: ActivityStore.FileCounts?
    /// Until the new activities are there. What follows, such as maps, can take much longer.
    private(set) var isReadingList = false
    private var task: Task<Void, Never>?

    private let sessions: SessionStore
    private let body: BodyCoordinator
    private let widgets: WidgetPublisher
    private let settings: UserDefaults
    private var lastAttempt: Date?
    /// Copies new files to the backup folder.
    @ObservationIgnored var backUp: () async -> Void = {}
    /// Called once the new activities are there.
    @ObservationIgnored var listRead: () -> Void = {}

    init(sessions: SessionStore, body: BodyCoordinator, widgets: WidgetPublisher, settings: UserDefaults) {
        self.sessions = sessions
        self.body = body
        self.widgets = widgets
        self.settings = settings
    }

    var isRunning: Bool { task != nil }
    var canStart: Bool { sessions.phase == .ready && !isRunning }

    func start(full: Bool = false) {
        guard let session = sessions.session, task == nil else { return }
        lastAttempt = .now
        isReadingList = true
        task = Task {
            await run(session, full: full)
            isReadingList = false
            task = nil
        }
    }

    /// Syncs when the last try is long enough ago, sooner when it failed on the way. Called when the app comes
    /// forward and while it stays open.
    func startIfDue(now: Date = .now) {
        guard AutoSync.isOn(in: settings), canStart, !sessions.isDemo else { return }
        var pause: TimeInterval? = sessions.source == .health ? AutoSync.healthInterval : AutoSync.interval
        if case .failed(let failure) = status { pause = AutoSync.pause(after: failure) }
        guard let pause, now.timeIntervalSince(lastAttempt ?? .distantPast) >= pause else { return }
        start()
    }

    func cancel() {
        task?.cancel()
        body.cancel()
    }

    /// Returns once nothing is being read any more.
    func stop() async {
        cancel()
        await task?.value
        await body.stop()
    }

    func finish() async { await task?.value }

    func close() {
        (status, lastSync, unfinishedFiles, lastAttempt) = (.idle, nil, nil, nil)
    }

    func failed(_ error: any Error) { status = .failed(SyncFailure(error)) }

    private func run(_ session: Session, full: Bool) async {
        // The first download takes about an hour. Without this, macOS slows it down behind other windows.
        let activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Syncing training")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        lastSync = try? await session.store.date(for: .lastSync)
        do {
            status = .readingList(count: 0)
            try await session.engine.syncActivities(full: full) { [weak self] count in
                await self?.update(.readingList(count: count))
            }
            lastSync = try await session.store.date(for: .lastSync)
            isReadingList = false
            listRead()
            await widgets.update()
            await backUp()
            // Before the files, which can take an hour.
            body.refresh()
            await body.finish()
            try Task.checkCancellation()
            try await readDetails(session)
            status = .idle
        } catch is HealthLocked {
            // Woken in the background with the iPhone locked. Worth another try as soon as it is opened.
            status = .idle
            lastAttempt = nil
        } catch {
            status = SyncFailure.isCancellation(error) ? .idle : .failed(SyncFailure(error))
            lastAttempt = .now
            await widgets.update()
        }
        let counts = try? await session.store.fileCounts()
        unfinishedFiles = wantsFiles(session) && !session.isDemo ? counts.flatMap { $0.pending > 0 ? $0 : nil } : nil
        // Also after a stop or an error: what did arrive is worth keeping.
        await backUp()
    }

    private func readDetails(_ session: Session) async throws {
        switch session.source {
        case .garmin:
            guard wantsFiles(session), !session.isDemo else { return }
            try await session.engine.syncDetails { [weak self] in await self?.update(.downloading(done: $0, total: $1)) }
        case .polar:
            try await session.engine.syncDetails { [weak self] in await self?.update(.downloading(done: $0, total: $1)) }
            await widgets.update()
        case .health:
            try await session.engine.syncDetails { [weak self] in await self?.update(.readingDetails(done: $0, total: $1)) }
            await widgets.update()
        }
    }

    /// From Polar always all of them: its list lacks the zones and the load that the reports are made of.
    private func wantsFiles(_ session: Session) -> Bool {
        session.source == .polar || session.source == .garmin && FilePolicy.current(in: settings) == .all
    }

    private func update(_ status: Status) { self.status = status }
}
