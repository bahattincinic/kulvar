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
        }
    }
#else
    struct MainView: View {
        var body: some View {
            TabView {
                tab(.overview)
                Tab {
                    ProgressTab()
                } label: {
                    Label("Progress", systemImage: "chart.bar.fill")
                }
                .accessibilityIdentifier("nav-progress")
                tab(.activities)
                Tab {
                    NavigationStack { SettingsView().navigationTitle("Settings") }
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("nav-settings")
            }
        }

        private func tab(_ item: Destination) -> some TabContent<Never> {
            Tab {
                NavigationStack { item.screen.asTabRoot { EmptyView() } }
            } label: {
                Label { Text(item.title) } icon: { Image(systemName: item.symbol) }
            }
            .accessibilityIdentifier("nav-\(item.rawValue)")
        }
    }

    /// The four reports share a tab, because a phone has room for five at most.
    private struct ProgressTab: View {
        @State private var report = Destination.volume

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
