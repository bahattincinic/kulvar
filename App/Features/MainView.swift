import KulvarModel
import SwiftUI

enum Destination: String, CaseIterable, Identifiable {
    case overview, volume, compare, activities

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .volume: "Volume"
        case .compare: "Compare"
        case .activities: "Activities"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "rectangle.grid.1x2"
        case .volume: "chart.bar.fill"
        case .compare: "chart.line.uptrend.xyaxis"
        case .activities: "list.bullet"
        }
    }

    @MainActor @ViewBuilder var screen: some View {
        switch self {
        case .overview: OverviewView()
        case .volume: VolumeView()
        case .compare: CompareView()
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
                ForEach(Destination.allCases) { item in
                    Tab {
                        NavigationStack {
                            // An inset, not a stack: the large title only collapses over a bare scroll view.
                            item.screen
                                .safeAreaInset(edge: .top, spacing: 0) {
                                    SyncStatusView(hidesWhenIdle: true).background(.bar)
                                }
                                .withActivityDetails()
                                .toolbar { ToolbarItem(placement: .primaryAction) { SyncButton() } }
                        }
                    } label: {
                        Label { Text(item.title) } icon: { Image(systemName: item.symbol) }
                    }
                    .accessibilityIdentifier("nav-\(item.rawValue)")
                }
                Tab {
                    NavigationStack { SettingsView().navigationTitle("Settings") }
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("nav-settings")
            }
        }
    }
#endif

extension View {
    fileprivate func withActivityDetails() -> some View {
        navigationDestination(for: Activity.self) { ActivityDetailView(activity: $0) }
    }
}
