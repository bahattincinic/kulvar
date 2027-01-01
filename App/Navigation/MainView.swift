import KulvarModel
import KulvarWorkouts
import SwiftUI

/// Every screen that can be asked for by name, from a widget or a card.
enum Destination: String, Sendable {
    case overview, activities, volume, compare, form, recovery, records, plan

    static let reports: [Destination] = [.volume, .compare, .form, .recovery]

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .activities: "Activities"
        case .volume: "Volume"
        case .compare: "Compare"
        case .form: "Form"
        case .recovery: .recovery
        case .records: "Records"
        case .plan: "Plan"
        }
    }
}

enum MainTab: String, CaseIterable, Identifiable {
    case overview, activities, analysis, records, plan

    var id: String { rawValue }

    init(_ destination: Destination) {
        self =
            switch destination {
            case .overview: .overview
            case .activities: .activities
            case .volume, .compare, .form, .recovery: .analysis
            case .records: .records
            case .plan: .plan
            }
    }

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .activities: "Activities"
        case .analysis: "Analysis"
        case .records: "Records"
        case .plan: "Plan"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .activities: "waveform.path.ecg"
        case .analysis: "chart.bar"
        case .records: "trophy"
        case .plan: "target"
        }
    }
}

/// The five sections: tabs in the top bar on a Mac, at the bottom on a phone.
struct MainView: View {
    @Environment(AppRouter.self) private var router
    @Environment(PersonalDataStore.self) private var personal
    @State private var showsSaveFailure = false
    @State private var tab = MainTab.overview
    @State private var report = Destination.volume
    @State private var paths: [MainTab: NavigationPath] = [:]

    var body: some View {
        sections
            .onChange(of: router.screen, initial: true) {
                guard let screen = router.screen else { return }
                if Destination.reports.contains(screen) { report = screen }
                open(MainTab(screen))
                if screen == .activities, let activity = router.activity {
                    paths[.activities] = NavigationPath([activity])
                    router.activity = nil
                }
                if screen == .plan, let race = router.race {
                    var path = NavigationPath([PlanPage.races])
                    path.append(RaceLink(id: race))
                    paths[.plan] = path
                    router.race = nil
                }
                if screen == .plan, let workout = router.workout {
                    var path = NavigationPath([PlanPage.workouts])
                    path.append(WorkoutLink(id: workout))
                    paths[.plan] = path
                    router.workout = nil
                }
                router.screen = nil
            }
            .modifier(FileReceiver())
            .onChange(of: personal.failedToSave) { if personal.failedToSave { showsSaveFailure = true } }
            .alert("This could not be saved. Check the free space on this device.", isPresented: $showsSaveFailure) {}
    }

    /// Goes to a section's first screen. An activity left open would cover what was asked for.
    private func open(_ section: MainTab) {
        paths[section] = nil
        tab = section
    }

    private func path(_ section: MainTab) -> Binding<NavigationPath> {
        Binding {
            paths[section] ?? NavigationPath()
        } set: {
            paths[section] = $0
        }
    }

    @ViewBuilder private func screen(_ section: MainTab) -> some View {
        switch section {
        case .overview: OverviewView()
        case .activities: ActivitiesView()
        case .analysis:
            Group {
                switch report {
                case .compare: CompareView()
                case .form: FormView()
                case .recovery where personal.body.showsRecovery: RecoveryView()
                default: VolumeView()
                }
            }
            .environment(\.report, $report)
            .environment(\.reports, Destination.reports.filter { $0 != .recovery || personal.body.showsRecovery })
            // Turned off in the settings while it was open.
            .onChange(of: personal.body.showsRecovery) { if !personal.body.showsRecovery, report == .recovery { report = .volume } }
        case .records: RecordsView()
        case .plan: PlanView()
        }
    }

    private func stack(_ section: MainTab) -> some View {
        NavigationStack(path: path(section)) {
            screen(section)
                .navigationDestination(for: Activity.self) { ActivityDetailView(activity: $0).shows(ActivityEntity.self, Int($0.id)) }
                .navigationDestination(for: PlanPage.self) { page in
                    switch page {
                    case .races: RacesView()
                    case .goals: GoalsView()
                    case .gear: GearView()
                    case .weight: WeightView()
                    case .workouts: WorkoutsView()
                    case .drills: DrillLibraryView()
                    case .exercises: ExerciseLibraryView()
                    }
                }
                .navigationDestination(for: RaceLink.self) { RaceDetailView(id: $0.id).shows(RaceEntity.self, $0.id) }
                .navigationDestination(for: GearLink.self) { GearDetailView(id: $0.id) }
                .navigationDestination(for: WorkoutLink.self) { WorkoutDetailView(id: $0.id) }
                .navigationDestination(for: Drill.self) { DrillView(drill: $0) }
                .navigationDestination(for: Exercise.self) { ExerciseView(exercise: $0) }
                #if os(iOS)
                    .modifier(PhoneBar())
                #endif
        }
    }

    #if os(macOS)
        private var sections: some View {
            stack(tab)
                .id(tab)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                .toolbar { MacBar(tab: tab, open: open) }
                .toolbarBackground(Theme.card, for: .windowToolbar)
                .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
                .frame(minWidth: 1020, minHeight: 640)
        }
    #else
        private var sections: some View {
            TabView(selection: $tab) {
                ForEach(MainTab.allCases) { section in
                    Tab(value: section) {
                        stack(section)
                    } label: {
                        Label {
                            Text(section.title)
                        } icon: {
                            Image(systemName: section.symbol)
                        }
                    }
                    .accessibilityIdentifier("nav-\(section.rawValue)")
                }
            }
        }
    #endif
}

#if os(macOS)
    private struct MacBar: ToolbarContent {
        var tab: MainTab
        var open: (MainTab) -> Void
        @Environment(\.openWindow) private var openWindow

        var body: some ToolbarContent {
            if #available(macOS 26, *) {
                ToolbarItem(placement: .navigation) { Wordmark().padding(.horizontal, 6) }.sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .principal) { tabs }.sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .primaryAction) { SyncButton() }.sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .primaryAction) { settings }.sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .navigation) { Wordmark().padding(.horizontal, 6) }
                ToolbarItem(placement: .principal) { tabs }
                ToolbarItem(placement: .primaryAction) { SyncButton() }
                ToolbarItem(placement: .primaryAction) { settings }
            }
        }

        private var settings: some View {
            Button {
                openWindow(id: SettingsView.windowID)
            } label: {
                Label("Settings", systemImage: "gearshape").foregroundStyle(Theme.secondary)
            }
            .accessibilityIdentifier("settings")
        }

        private var tabs: some View {
            HStack(spacing: 6) {
                ForEach(MainTab.allCases) { section in
                    let isSelected = section == tab
                    Button {
                        open(section)
                    } label: {
                        Text(section.title)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Theme.text : Theme.secondary)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .overlay(alignment: .bottom) {
                                if isSelected { Capsule().fill(Theme.brand).frame(height: 3).padding(.horizontal, 12) }
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("nav-\(section.rawValue)")
                }
            }
        }
    }
#else
    /// The page names itself, so the bar's title is only there for the way back.
    struct QuietTitle: ViewModifier {
        @Environment(\.isWideLayout) private var isWide

        func body(content: Content) -> some View {
            content
                .navigationBarTitleDisplayMode(.inline)
                // On an iPad the tabs are in the title's place, and anything there would need a second row.
                .toolbar(removing: isWide ? .title : nil)
                .toolbar { if !isWide { ToolbarItem(placement: .principal) { Text(verbatim: "") } } }
        }
    }

    /// The mark, the sync and the settings above every section's first screen.
    private struct PhoneBar: ViewModifier {
        @State private var showsSettings = false

        func body(content: Content) -> some View {
            content
                .modifier(QuietTitle())
                .toolbar {
                    // The name is no button, so it does not get a button's glass.
                    if #available(iOS 26, *) {
                        ToolbarItem(placement: .topBarLeading) { Wordmark().fixedSize() }.sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .topBarLeading) { Wordmark() }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        SyncButton()
                        Button("Settings", systemImage: "gearshape") { showsSettings = true }
                            .tint(Theme.secondary)
                            .accessibilityIdentifier("settings")
                    }
                }
                .sheet(isPresented: $showsSettings) {
                    NavigationStack {
                        SettingsView()
                            .navigationTitle("Settings")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("Done") { showsSettings = false }.accessibilityIdentifier("settings-done")
                                }
                            }
                    }
                }
        }
    }
#endif
