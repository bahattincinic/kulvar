import KulvarModel
import SwiftUI

enum Destination: String, CaseIterable, Identifiable {
    case overview, volume, compare, form, records, activities

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .volume: "Volume"
        case .compare: "Compare"
        case .form: "Form"
        case .records: "Records"
        case .activities: "Activities"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "rectangle.grid.1x2"
        case .volume: "chart.bar.fill"
        case .compare: "chart.line.uptrend.xyaxis"
        case .form: "waveform.path.ecg"
        case .records: "trophy.fill"
        case .activities: "list.bullet"
        }
    }

    @MainActor @ViewBuilder var screen: some View {
        switch self {
        case .overview: OverviewView()
        case .volume: VolumeView()
        case .compare: CompareView()
        case .form: FormView()
        case .records: RecordsView()
        case .activities: ActivitiesView()
        }
    }
}

#if os(macOS)
    struct MainView: View {
        @Environment(AppModel.self) private var model
        @State private var destination: Destination? = .overview

        var body: some View {
            NavigationSplitView {
                List(Destination.allCases, selection: $destination) { item in
                    Label { Text(item.title) } icon: { Image(systemName: item.symbol) }
                        .accessibilityIdentifier("nav-\(item.rawValue)")
                        .tag(item)
                }
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
                .safeAreaInset(edge: .bottom) { SyncStatusView().padding(14) }
            } detail: {
                NavigationStack {
                    (destination ?? .overview).screen.withActivityDetails()
                }
                .id(destination)
                .toolbar { ToolbarItem(placement: .primaryAction) { SyncButton() } }
            }
            .frame(minWidth: 1020, minHeight: 640)
            .onChange(of: model.requestedScreen, initial: true) {
                guard let screen = model.requestedScreen else { return }
                destination = screen
                model.requestedScreen = nil
            }
        }
    }
#else
    struct MainView: View {
        private enum Section { case overview, progress, activities, settings }

        @Environment(AppModel.self) private var model
        @State private var section = Section.overview
        @State private var report = Destination.volume
        @State private var overviewPath = NavigationPath()
        @State private var activitiesPath = NavigationPath()

        var body: some View {
            TabView(selection: $section) {
                tab(.overview, .overview, path: $overviewPath)
                Tab(value: .progress) {
                    ProgressTab(report: $report)
                } label: {
                    Label("Progress", systemImage: "chart.bar.fill")
                }
                .accessibilityIdentifier("nav-progress")
                tab(.activities, .activities, path: $activitiesPath)
                Tab(value: .settings) {
                    NavigationStack { SettingsView().navigationTitle("Settings") }
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("nav-settings")
            }
            .onChange(of: model.requestedScreen, initial: true) {
                guard let screen = model.requestedScreen else { return }
                switch screen {
                case .overview: section = .overview
                case .activities:
                    // An activity left open would cover the list that was asked for.
                    activitiesPath = NavigationPath()
                    section = .activities
                case .volume, .compare, .form, .records: (section, report) = (.progress, screen)
                }
                model.requestedScreen = nil
            }
        }

        private func tab(_ item: Destination, _ section: Section, path: Binding<NavigationPath>) -> some TabContent<Section> {
            Tab(value: section) {
                NavigationStack(path: path) { item.screen.asTabRoot { EmptyView() } }
            } label: {
                Label { Text(item.title) } icon: { Image(systemName: item.symbol) }
            }
            .accessibilityIdentifier("nav-\(item.rawValue)")
        }
    }

    /// The four reports share a tab, because a phone has room for five at most.
    private struct ProgressTab: View {
        @Binding var report: Destination

        var body: some View {
            NavigationStack {
                report.screen
                    .asTabRoot {
                        Picker("Report", selection: $report) {
                            ForEach([Destination.volume, .compare, .form, .records]) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, Theme.spacing)
                        .padding(.vertical, 8)
                        .accessibilityIdentifier("report")
                    }
            }
        }
    }

    extension View {
        /// What every tab's first screen carries: the sync status, the sync button and the way into an activity.
        fileprivate func asTabRoot(@ViewBuilder controls: () -> some View) -> some View {
            // An inset, not a stack: the large title only collapses over a bare scroll view.
            safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    controls()
                    SyncStatusView(hidesWhenIdle: true)
                }
                .background(.bar)
            }
            .withActivityDetails()
            .toolbar { ToolbarItem(placement: .primaryAction) { SyncButton() } }
        }
    }
#endif

extension View {
    fileprivate func withActivityDetails() -> some View {
        navigationDestination(for: Activity.self) { ActivityDetailView(activity: $0) }
    }
}
