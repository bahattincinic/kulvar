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
    #if os(macOS)
        @State private var updater = Updater()
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { await model.start() }
        }
        #if os(macOS)
            .defaultSize(width: 1320, height: 880)
            .windowToolbarStyle(.unified(showsTitle: false))
            .commands {
                CommandGroup(after: .appInfo) { Button("Check for Updates…") { updater.check() } }
                CommandGroup(replacing: .newItem) {
                    Button("Sync") { model.sync() }
                        .keyboardShortcut("r")
                        .disabled(!model.canSync)
                }
            }
        #endif

        #if os(macOS)
            Settings {
                SettingsView()
                    .environment(model)
                    .environment(updater)
                    .preferredColorScheme(.dark)
                    .tint(Theme.accent)
                    .frame(width: 480, height: 640)
            }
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
        .onChange(of: scenePhase) { if scenePhase == .active { model.syncIfDue() } }
        .task {
            // For a window that stays open all day.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                model.syncIfDue()
            }
        }
    }
}
