import AppIntents
import SwiftUI

@main
enum Main {
    static func main() {
        #if os(macOS)
            if CommandLine.arguments.contains(AssistantProcess.argument) {
                Task { await AssistantProcess.run() }
                dispatchMain()
            }
        #endif
        // Unit tests run inside the app. It must not open a person's training next to them.
        if NSClassFromString("XCTestCase") != nil { return TestHost.main() }
        KulvarApp.main()
    }
}

private struct TestHost: App {
    var body: some Scene { WindowGroup { Color.clear } }
}

struct KulvarApp: App {
    @State private var app: AppContainer
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system
    #if os(macOS)
        @State private var updater = Updater()
        @Environment(\.openWindow) private var openWindow
    #endif

    init() {
        let app = AppContainer(.standard(.current))
        _app = State(initialValue: app)
        // Siri and Shortcuts ask the same app that is on screen.
        AppDependencyManager.shared.add(dependency: app)
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
                .environment(app)
                .preferredColorScheme(appearance.colorScheme)
                .tint(Theme.accent)
                .task { await app.start() }
        }
        #if os(iOS)
            .backgroundTask(.appRefresh(BackgroundSync.identifier)) {
                await BackgroundSync.schedule()
                await app.syncInBackground()
            }
        #endif
        #if os(macOS)
            .defaultSize(width: 1320, height: 880)
            .windowToolbarStyle(.unified(showsTitle: false))
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { openWindow(id: SettingsView.windowID) }.keyboardShortcut(",")
                }
                CommandGroup(after: .appInfo) { Button("Check for Updates…") { updater.check() } }
                CommandGroup(replacing: .newItem) {
                    Button("Sync") { app.sync.start() }
                    .keyboardShortcut("r")
                    .disabled(!app.sync.canStart)
                }
            }
        #endif

        #if os(macOS)
            // Not a Settings scene, whose window is a fixed panel that cannot be made larger.
            Window("Settings", id: SettingsView.windowID) {
                SettingsView()
                    .environment(app)
                    .environment(updater)
                    .preferredColorScheme(appearance.colorScheme)
                    .tint(Theme.accent)
            }
            .defaultSize(width: 880, height: 620)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .commandsRemoved()
            .handlesExternalEvents(matching: [])
        #endif
    }
}

/// Picks between connecting and the app itself.
private struct RootView: View {
    var app: AppContainer
    @Environment(SessionStore.self) private var sessions
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch sessions.phase {
            case .loading, .switching: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .needsKey: OnboardingView()
            case .failed: OpeningFailedView()
            case .ready: MainView()
            }
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                app.cameForward()
                app.cloud.changed()
            }
            #if os(iOS)
                if scenePhase == .background { BackgroundSync.schedule() }
            #endif
        }
        .onOpenURL { app.router.open($0) }
        // A widget opens its screen in the window that is there, not in a new one.
        .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        .task {
            // For a window that stays open all day.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                app.sync.startIfDue()
            }
        }
    }
}
