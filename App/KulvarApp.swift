import SwiftUI

@main
struct KulvarApp: App {
    @State private var model = AppModel(launch: .current)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { await model.start() }
        }
        #if os(macOS)
            .defaultSize(width: 1180, height: 800)
            .windowToolbarStyle(.unified(showsTitle: false))
            .commands {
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
                    .preferredColorScheme(.dark)
                    .tint(Theme.accent)
                    .frame(width: 460, height: 420)
            }
        #endif
    }
}

/// Picks between connecting and the app itself.
private struct RootView: View {
    @Environment(AppModel.self) private var model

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
    }
}
