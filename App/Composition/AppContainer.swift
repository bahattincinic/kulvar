import KulvarModel
import KulvarPolar
import KulvarStats
import Observation
import SwiftUI

/// Makes the parts of the app and ties them together. Nothing else knows all of them, and screens get only what they
/// use, from the environment.
@MainActor
final class AppContainer {
    let router = AppRouter()
    let personal: PersonalDataStore
    let sessions: SessionStore
    let training = TrainingStore()
    let body: BodyCoordinator
    let widgets: WidgetPublisher
    let sync: SyncCoordinator
    let cloud: CloudSync
    let transfer: TransferService
    let reminders: ReminderPlanner
    let search: SearchIndex
    #if os(macOS)
        let backup: Backup
        let aiAccess: AIAccess
    #endif
    private let launch: LaunchOptions

    init(_ outside: Dependencies) {
        let launch = outside.launch
        self.launch = launch
        let (sessions, personal, training) = (SessionStore(outside), PersonalDataStore(outside.place), training)
        self.sessions = sessions
        self.personal = personal
        let body = BodyCoordinator(sessions: sessions, personal: personal, health: outside.health)
        self.body = body
        #if os(iOS)
            let showsDemo = launch.startsInDemo
        #else
            let showsDemo = false
        #endif
        widgets = WidgetPublisher(outside.widgets, personal: personal, showsDemo: showsDemo)
        sync = SyncCoordinator(sessions: sessions, body: body, widgets: widgets, settings: outside.place.settings)
        reminders = ReminderPlanner(outside.reminders, sessions: sessions, races: personal.races)
        search = SearchIndex(outside.search, settings: outside.place.settings)
        let data = { sessions.session.map { _ in PersonalData(personal: personal, body: body, activities: training.activities) } }
        cloud = CloudSync(outside.cloud, outside.place)
        cloud.data = data
        cloud.isDemo = { sessions.isDemo }
        transfer = TransferService(sessions: sessions, personal: personal, router: router, data: data)
        #if os(macOS)
            let backup = Backup(outside.place)
            self.backup = backup
            aiAccess = AIAccess {
                sessions.session?.trainingSource(goals: personal.goals.all, races: personal.races.all)
            }
            // The demo has nothing worth keeping.
            sync.backUp = {
                guard let session = sessions.session, !session.isDemo, let activities = try? await session.store.activities() else { return }
                await backup.run(activities, from: session.files)
            }
        #endif
        outside.reminders?.onOpen = { [router] in router.showRace($0) }
        followChanges()
        followSessions()
    }

    private func followChanges() {
        let (widgets, cloud, sync, personal, sessions) = (widgets, cloud, sync, personal, sessions)
        let updateSearch = { [search, training] in if !sessions.isDemo { search.update(training.activities, personal.races.all) } }
        personal.goals.onChange = {
            cloud.changed()
            Task { await widgets.update() }
        }
        personal.races.onChange = { [reminders] in
            cloud.changed()
            reminders.update()
            updateSearch()
            Task { await widgets.update() }
        }
        personal.workouts.onChange = { cloud.changed() }
        personal.journal.onChange = { cloud.changed() }
        personal.body.onChange = { Task { await widgets.update() } }
        training.onChange = { activities in
            personal.follow(activities)
            sessions.showedActivities()
            // A sync changes the list many times, and updates the widgets once at its end.
            if !sync.isRunning { await widgets.update() }
            if !sync.isReadingList { updateSearch() }
        }
        sync.listRead = updateSearch
        training.onFailure = {
            sync.failed($0)
            sessions.showedActivities()
        }
    }

    private func followSessions() {
        let (widgets, cloud, sync, personal, training, body, transfer) = (widgets, cloud, sync, personal, training, body, transfer)
        sessions.hooks.polarExtras = {
            var extras: PolarSignIn.Extras = []
            // Only what is read from there.
            if personal.body.showsRecovery, !Source.polar.measures.subtracting(body.measuresFromHealth(beside: .polar)).isEmpty { extras.insert(.days) }
            if personal.body.showsWeight { extras.insert(.weight) }
            return extras
        }
        sessions.hooks.opened = { [reminders, launch] session in
            personal.load(demo: session.isDemo, showsBody: launch.showsDemoBody)
            reminders.update()
            widgets.open(session)
            cloud.start()
            training.open(session)
            sync.start()
        }
        sessions.hooks.stop = { await sync.stop() }
        sessions.hooks.resumed = { sync.start() }
        sessions.hooks.closed = { [weak self] session in
            await training.stop()
            await self?.search.clear()
            #if os(macOS)
                // The next account must not end up in the same folder.
                if !session.isDemo { self?.backup.turnOff() }
            #endif
            await widgets.close()
            transfer.deleteExport()
            body.close()
            training.close()
            sync.close()
        }
    }

    // MARK: - From the system

    func start() async {
        #if os(iOS)
            WatchLink.shared.start()
        #endif
        #if os(macOS)
            // Tests and the demo must not take the address from the real app.
            if !launch.usesDemoServer, !launch.startsInDemo { Task { await aiAccess.start() } }
        #endif
        await sessions.start()
    }

    /// The app is on screen again, or still.
    func cameForward() {
        // The iPhone was locked when the app was woken, or the disk was full.
        if sessions.phase == .failed { Task { await sessions.start() } }
        sync.startIfDue()
    }

    /// A sync while the app is not on screen, for the widgets. The system ends it when it takes too long.
    func syncInBackground() async {
        #if os(iOS)
            // Without a window nothing else has done this, and the watch would keep what it has.
            WatchLink.shared.start()
        #endif
        await sessions.start()
        sync.startIfDue()
        await withTaskCancellationHandler {
            await sync.finish()
        } onCancel: {
            Task { @MainActor in self.sync.cancel() }
        }
    }
}

extension View {
    /// Gives a window the parts its screens ask for.
    func environment(_ app: AppContainer) -> some View {
        let view = environment(app.router).environment(app.personal).environment(app.sessions).environment(app.training)
            .environment(app.body).environment(app.sync).environment(app.cloud).environment(app.transfer).environment(app.reminders)
        #if os(macOS)
            return view.environment(app.backup).environment(app.aiAccess)
        #else
            return view
        #endif
    }
}
