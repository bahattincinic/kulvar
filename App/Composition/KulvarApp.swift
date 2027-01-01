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
        KulvarApp.main()
    }
}

struct KulvarApp: App {
    @State private var model = AppModel(launch: .current)
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system
    #if os(macOS)
        @State private var updater = Updater()
        @Environment(\.openWindow) private var openWindow
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(appearance.colorScheme)
                .tint(Theme.accent)
                .task { await model.start() }
        }
        #if os(iOS)
            .backgroundTask(.appRefresh(BackgroundSync.identifier)) {
                await BackgroundSync.schedule()
                await model.syncInBackground()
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
                    Button("Sync") { model.sync() }
                        .keyboardShortcut("r")
                        .disabled(!model.canSync)
                }
            }
        #endif

        #if os(macOS)
            // Not a Settings scene, whose window is a fixed panel that cannot be made larger.
            Window("Settings", id: SettingsView.windowID) {
                SettingsView()
                    .environment(model)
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
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.phase {
            case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .needsKey: OnboardingView()
            case .ready: MainView()
            }
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                model.syncIfDue()
                model.cloud.changed()
            }
            #if os(iOS)
                if scenePhase == .background { BackgroundSync.schedule() }
            #endif
        }
        .onOpenURL { url in
            if url.isFileURL {
                model.receivedFile = url
            } else if url.scheme == WidgetFile.scheme { model.requestedScreen = url.host().flatMap(Destination.init) }
        }
        // A widget opens its screen in the window that is there, not in a new one.
        .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        .task {
            // For a window that stays open all day.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                model.syncIfDue()
            }
        }
    }
}
