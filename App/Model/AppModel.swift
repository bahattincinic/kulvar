import Foundation
import KulvarConnect
import KulvarDemo
import KulvarGarmin
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarStats
import KulvarStorage
import KulvarSync
import KulvarWorkouts
import Observation
import WidgetKit

/// The state every screen shares: who is connected, what has been synced, and the sync itself.
@MainActor @Observable
final class AppModel {
    enum Phase { case loading, needsKey, ready }

    enum SyncStatus: Equatable {
        case idle
        case readingList(count: Int)
        case downloading(done: Int, total: Int)
        case readingDetails(done: Int, total: Int)
        case failed(SyncFailure)
    }

    private(set) var phase = Phase.loading
    private(set) var activities: [Activity] = []
    private(set) var syncStatus = SyncStatus.idle
    private(set) var lastSync: Date?
    /// How far the download of maps and charts is, when it is not done and will go on.
    private(set) var unfinishedFiles: ActivityStore.FileCounts?
    private(set) var session: Session?

    /// The screen a widget or a card asked for, until it is shown.
    var requestedScreen: Destination?
    /// What the activities screen should show, until it does.
    var requestedFilter: ActivityFilter?
    /// The race a reminder was about, until its page is open.
    var requestedRace: Race.ID?

    /// A workout to open, and a file that was sent to Kulvar and has to be read first.
    var requestedWorkout: Workout.ID?
    var receivedFile: URL?

    let goals = SavedList<Goal>()
    let races = SavedList<Race>()
    let workouts = WorkoutStore()
    let journal = JournalStore()
    let overview = CardLayout<OverviewCard>()
    let plan = CardLayout<PlanCard>()
    let body = BodyStore()
    let reminders = RaceReminders()
    let cloud: CloudSync
    /// How far an export or import is, while there is one.
    var transferProgress: Double?
    #if os(macOS)
        let backup = Backup()
        @ObservationIgnored private(set) lazy var aiAccess = AIAccess { [weak self] in
            guard let self else { return nil }
            return session?.trainingSource(goals: goals.all, races: races.all)
        }
    #endif

    private let keys: any KeyStore
    private let polarKeys: PolarKeys
    private let launch: LaunchOptions
    private var syncTask: Task<Void, Never>?
    private var lastAttempt: Date?
    private var observation: Task<Void, Never>?
    @ObservationIgnored var bodyTask: Task<Void, Never>?

    init(launch: LaunchOptions) {
        self.launch = launch
        let isInvented = launch.usesDemoServer || launch.startsInDemo
        keys = isInvented ? InMemoryKeyStore() : KeychainKeyStore()
        polarKeys = isInvented ? PolarKeys(InMemoryKeyStore()) : PolarKeys()
        cloud = launch.usesDemoCloud
            ? CloudSync(.folder(.temporaryDirectory.appending(path: "DemoCloud-\(UUID().uuidString)"))) : CloudSync(.container)
        cloud.model = self
        goals.onChange = { [weak self] in
            self?.cloud.changed()
            Task { await self?.updateWidgets() }
        }
        workouts.onChange = { [weak self] in self?.cloud.changed() }
        body.onChange = { [weak self] in Task { await self?.updateWidgets() } }
        journal.onChange = { [weak self] in self?.cloud.changed() }
        races.onChange = { [weak self] in
            self?.goals.onChange()
            self?.updateReminders()
        }
        reminders.onOpen = { [weak self] race in
            self?.requestedRace = race
            self?.requestedScreen = .plan
        }
    }

    var isDemo: Bool { session?.isDemo ?? false }
    var source: Source { session?.source ?? .garmin }
    var isSyncing: Bool { syncTask != nil }
    var canSync: Bool { phase == .ready && !isSyncing }

    // MARK: - Connecting

    func start() async {
        guard phase == .loading, session == nil else { return }
        #if os(iOS)
            WatchLink.shared.start()
        #endif
        #if os(macOS)
            // Tests and the demo must not take the address from the real app.
            if !launch.usesDemoServer, !launch.startsInDemo { Task { await aiAccess.start() } }
        #endif
        if launch.startsInDemo { return startDemo() }
        #if os(iOS)
            if Source.remembered == .health, !launch.usesDemoServer, let session = try? Session.health() {
                return open(session)
            }
        #endif
        do {
            if Source.remembered == .polar, !launch.usesDemoServer, let credentials = try polarKeys.load() {
                return open(try .polar(makePolarClient(credentials)))
            }
            guard let key = try keys.load() else {
                phase = .needsKey
                return
            }
            open(try makeSession(makeClient(key: key)))
        } catch {
            phase = .needsKey
        }
    }

    /// Where else the training can come from on this device. The demo stands for no source, so there it is all of them.
    var otherSources: [Source] {
        Source.available.filter { $0 != source || isDemo && !launch.usesDemoServer }
    }

    /// Checks the key with Garmin before keeping it, and before giving up the source in use.
    func connect(key: String) async throws {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let client = makeClient(key: key)
        try await client.checkKey()
        try await take(.garmin) {
            let session = try makeSession(client)
            try keys.save(key)
            return session
        }
    }

    /// Opens a source that has answered, in the place of the one before it if there is one.
    private func take(_ source: Source, open make: () throws -> Session) async throws {
        do {
            if session != nil {
                try await close(for: source)
                phase = .loading
            }
            open(try make())
        } catch {
            phase = .needsKey
            throw error
        }
        if !isDemo { Source.remember(source == .garmin ? nil : source) }
    }

    /// Connects with the person's own Polar client. `ask` shows Polar's permission page and gives back where it led.
    func connectPolar(clientID: String, secret: String, ask: (URL) async throws -> URL) async throws {
        let credentials = PolarCredentials(
            clientID: clientID.trimmingCharacters(in: .whitespacesAndNewlines),
            clientSecret: secret.trimmingCharacters(in: .whitespacesAndNewlines))
        let client = makePolarClient(credentials)
        if launch.usesDemoServer {
            try await client.signIn(code: demoPolarCode)
            return try await take(.polar) { try .demoPolar(client) }
        }
        let page = PolarSignIn(clientID: credentials.clientID, extras: polarExtras)
        try await client.signIn(code: page.code(from: ask(page.url)))
        try await take(.polar) { try .polar(client) }
    }

    /// Asks Polar for what was turned on after it was connected. Nothing that is on this device is read again.
    func allowMoreOfPolar(ask: (URL) async throws -> URL) async throws {
        guard let session, session.source == .polar, let credentials = try polarKeys.load() else { throw SyncFailure.invalidKey }
        let page = PolarSignIn(clientID: credentials.clientID, extras: polarExtras)
        let client = makePolarClient(credentials)
        let code = launch.usesDemoServer ? demoPolarCode : try page.code(from: await ask(page.url))
        // The access there is now ends with the new one, so nothing may be using it.
        await stopReading()
        do { try await client.signIn(code: code) } catch {
            sync()
            throw error
        }
        // The same store, so everything on screen can stay.
        self.session = session.with(client)
        sync()
    }

    private var demoPolarCode: String { polarExtras.isEmpty ? DemoPolar.code : DemoPolar.codeWithExtras }

    private func stopReading() async {
        syncTask?.cancel()
        bodyTask?.cancel()
        await syncTask?.value
        await bodyTask?.value
    }

    private func makePolarClient(_ credentials: PolarCredentials) -> PolarClient {
        launch.usesDemoServer
            ? PolarClient(credentials, keys: polarKeys, transport: DemoPolar(), pacing: .immediate)
            : PolarClient(credentials, keys: polarKeys, transport: URLSessionTransport())
    }

    #if os(iOS)
        /// Asks for permission first. iOS does not say what the answer was, so an empty list is explained later.
        func connectHealth() async throws {
            if !launch.usesDemoServer { try await HealthKitReader().requestAccess() }
            try await take(.health) { try launch.usesDemoServer ? .demoHealth() : .health() }
        }
    #endif

    func startDemo() {
        guard let session = try? Session.demo() else { return phase = .needsKey }
        open(session)
    }

    /// Forgets the key and deletes everything stored on this device.
    func disconnect() async throws {
        try await close()
        phase = .needsKey
    }

    /// Ends the session and deletes what it stored. The access of the source that comes next is kept.
    private func close(for next: Source? = nil) async throws {
        await stopReading()
        observation?.cancel()
        if !isDemo || launch.usesDemoServer {
            if next != .garmin { try keys.delete() }
            if next != .polar { try polarKeys.delete() }
        }
        if !isDemo { Source.remember(nil) }
        try await session?.erase()
        #if os(macOS)
            // The next account must not end up in the same folder.
            if !isDemo { backup.turnOff() }
        #endif
        if showsInWidgets {
            WidgetFile.delete()
            WidgetCenter.shared.reloadAllTimelines()
            updateWatch()
        }
        session = nil
        body.show(days: [], source: [], health: [])
        body.problem = nil
        activities = []
        lastSync = nil
        unfinishedFiles = nil
        syncStatus = .idle
    }

    private func makeClient(key: String) -> GarminClient {
        launch.usesDemoServer ? Session.demoClient(key: key) : GarminClient(apiKey: key, transport: URLSessionTransport())
    }

    private func makeSession(_ client: GarminClient) throws -> Session {
        try launch.usesDemoServer ? .demo(client) : .live(client)
    }

    private func open(_ session: Session) {
        self.session = session
        goals.load(demo: session.isDemo)
        races.load(demo: session.isDemo)
        workouts.load(demo: session.isDemo)
        journal.load(demo: session.isDemo)
        updateReminders()
        body.load(demo: session.isDemo, isOn: launch.showsDemoBody)
        hideUnusedCards()
        overview.load(demo: session.isDemo)
        if session.isDemo, body.showsRecovery { overview.add(.recovery) }
        plan.load(demo: session.isDemo)
        cloud.start()
        observation = Task { [weak self] in
            do {
                self?.lastSync = try await session.store.date(for: .lastSync)
                for try await activities in session.store.activityUpdates() {
                    self?.activities = activities
                    self?.journal.follow(activities)
                    self?.followRaces(activities)
                    self?.phase = .ready
                    // A sync changes the list many times, and updates the widgets once at its end.
                    if self?.isSyncing == false { await self?.updateWidgets() }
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
        lastAttempt = .now
        syncTask = Task {
            await run(session, full: full)
            syncTask = nil
        }
    }

    /// Syncs when the last try is long enough ago, sooner when it failed on the way. Called when the app comes
    /// forward and while it stays open.
    func syncIfDue(now: Date = .now) {
        guard AutoSync.isOn, canSync, !isDemo else { return }
        var pause: TimeInterval? = source == .health ? AutoSync.healthInterval : AutoSync.interval
        if case .failed(let failure) = syncStatus { pause = AutoSync.pause(after: failure) }
        guard let pause, now.timeIntervalSince(lastAttempt ?? .distantPast) >= pause else { return }
        sync()
    }

    func stopSync() {
        syncTask?.cancel()
        bodyTask?.cancel()
    }

    /// A sync while the app is not on screen, for the widgets. The system ends it when it takes too long.
    func syncInBackground() async {
        await start()
        syncIfDue()
        await withTaskCancellationHandler {
            await syncTask?.value
        } onCancel: {
            Task { @MainActor in self.stopSync() }
        }
    }

    private func run(_ session: Session, full: Bool) async {
        // The first download takes about an hour. Without this, macOS slows it down behind other windows.
        let activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Syncing training")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        do {
            syncStatus = .readingList(count: 0)
            try await session.engine.syncActivities(full: full) { [weak self] count in
                await self?.update(.readingList(count: count))
            }
            lastSync = try await session.store.date(for: .lastSync)
            await updateWidgets()
            await backUp()
            // Before the files, which can take an hour.
            refreshBody()
            await bodyTask?.value
            switch session.source {
            case .garmin where FilePolicy.current == .all && !session.isDemo:
                try await session.engine.syncDetails { [weak self] done, total in
                    await self?.update(.downloading(done: done, total: total))
                }
            case .garmin: break
            case .polar:
                // Always all of them: the list lacks the zones and the load that the reports are made of.
                try await session.engine.syncDetails { [weak self] done, total in
                    await self?.update(.downloading(done: done, total: total))
                }
                await updateWidgets()
            case .health:
                try await session.engine.syncDetails { [weak self] done, total in
                    await self?.update(.readingDetails(done: done, total: total))
                }
                await updateWidgets()
            }
            syncStatus = .idle
        } catch is HealthLocked {
            // Woken in the background with the iPhone locked. Worth another try as soon as it is opened.
            syncStatus = .idle
            lastAttempt = nil
        } catch {
            syncStatus = SyncFailure.isCancellation(error) ? .idle : .failed(SyncFailure(error))
            lastAttempt = .now
            await updateWidgets()
        }
        await countFiles(session)
        // Also after a stop or an error: what did arrive is worth keeping.
        await backUp()
    }

    private func countFiles(_ session: Session) async {
        let counts = try? await session.store.fileCounts()
        let isWanted = !session.isDemo && (session.source == .polar || session.source == .garmin && FilePolicy.current == .all)
        unfinishedFiles = isWanted ? counts.flatMap { $0.pending > 0 ? $0 : nil } : nil
    }

    /// Opens the activities screen on a part of the training.
    func showActivities(_ filter: ActivityFilter) {
        requestedFilter = filter
        requestedScreen = .activities
    }

    /// Copies new files to the backup folder. The demo has nothing worth keeping.
    func backUp() async {
        #if os(macOS)
            guard let session, !session.isDemo, let activities = try? await session.store.activities() else { return }
            await backup.run(activities, from: session.files)
        #endif
    }

    /// Demo data stays off a Mac's desktop, where it would replace the person's own. In the simulator it is wanted.
    private var showsInWidgets: Bool {
        #if os(iOS)
            !isDemo || launch.startsInDemo
        #else
            !isDemo
        #endif
    }

    func updateWidgets() async {
        guard let session, showsInWidgets, let activities = try? await session.store.activities() else { return }
        let (goals, races, updated) = (goals.all, races.all, lastSync)
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        #if os(iOS)
            // For the watch. On a Mac the widgets' file lies where other apps can read it.
            let (days, weights, weightGoal) = (body.days, body.showsWeight ? body.trend : nil, body.goal)
        #endif
        await Task.detached {
            var digest = TrainingDigest(
                activities: activities, goals: goals, races: races, updated: updated, language: language,
                now: Calendar.trainingNow())
            #if os(iOS)
                digest.add(days: days, weights: weights, goal: weightGoal, now: Calendar.trainingNow())
            #endif
            try? WidgetFile.write(digest)
        }.value
        WidgetCenter.shared.reloadAllTimelines()
        updateWatch()
    }

    /// Asks for permission if nobody has yet. What was planned before the answer is lost, so it is planned again.
    func allowReminders() async -> Bool {
        let isAllowed = await reminders.requestPermission()
        if isAllowed { updateReminders() }
        return isAllowed
    }

    /// The demo's races are invented, so nobody is woken for them.
    private func updateReminders() {
        if !isDemo { reminders.schedule(races.all.reminders(now: Calendar.trainingNow())) }
    }

    private func updateWatch() {
        #if os(iOS)
            WatchLink.shared.update()
        #endif
    }

    private func update(_ status: SyncStatus) { syncStatus = status }

    func track(for activity: Activity) async throws -> Track? {
        guard let engine = session?.engine else { return nil }
        // Reading and decoding a file takes a moment, so it stays off the main actor.
        return try await Task.detached { try await engine.track(for: activity) }.value
    }

    /// What the source said about an activity besides the numbers of the lists.
    func readings(of activity: Activity) async -> Readings {
        (try? await session?.store.readings(of: activity.id)) ?? Readings()
    }

    /// The original FIT file, once it has been downloaded.
    func file(for activity: Activity) -> Data? { session?.files.read(activity.id) }

    // MARK: - Races

    /// The race of the plan an activity is the recording of.
    func race(of activity: Activity) -> Race? { races.all.first { $0.isRecorded(by: activity, among: activities) } }

    /// What the person said, or else what the source and the plan say.
    func isRace(_ activity: Activity) -> Bool {
        journal.journal.entry(activity).isRace ?? (activity.isRace == true || race(of: activity) != nil)
    }

    func setIsRace(_ isRace: Bool, for activity: Activity) {
        if !isRace { link(activity, to: nil) }
        journal.change(activity) { $0.isRace = isRace }
    }

    /// The recordings that were chosen keep to their races when another source numbers them anew.
    private func followRaces(_ activities: [Activity]) {
        var all = races.all
        let moved = all.follow(activities)
        if !moved.isEmpty { races.update(saving: all.filter { moved.contains($0.id) }, removing: []) }
    }

    /// Makes an activity the recording of a race, or of none.
    func link(_ activity: Activity, to race: Race?) {
        if var former = self.race(of: activity), former.id != race?.id {
            former.recording = .none
            former.recordingStart = nil
            races.save(former)
            journal.change(activity) { $0.isRace = true }
        }
        guard var race else { return }
        race.recording = .activity(activity.id)
        race.recordingStart = activity.start
        races.save(race)
        journal.change(activity) { $0.isRace = true }
    }

    func records() async -> [Records.Record] {
        guard let store = session?.store, let entries = try? await store.recordEntries() else { return [] }
        let activities = activities
        return await Task.detached { Records(activities, entries: entries).records }.value
    }

    /// The best power for each duration in the 90 days before an activity, in the same sport.
    func powerBests(before activity: Activity) async -> [Int: Double] {
        let end = activity.localStart.addingTimeInterval(-1)
        let range = end.addingTimeInterval(-90 * 24 * 3600)...end
        return (try? await session?.store.powerBests(activity.sport, durations: PowerCurve.durations, in: range)) ?? [:]
    }
}
