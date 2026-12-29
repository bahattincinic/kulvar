import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(FilePolicy.storageKey) private var filePolicy = FilePolicy.platformDefault
    @State private var asksToDisconnect = false
    @State private var disconnectFailed = false

    var body: some View {
        Form {
            LanguageSection()
            Section("Sync") {
                Picker("Maps and charts", selection: $filePolicy) {
                    Text("Download all").tag(FilePolicy.all)
                    Text("When an activity is opened").tag(FilePolicy.whenOpened)
                }
                Button("Sync all history again") { model.sync(full: true) }
                    .disabled(!model.canSync)
                Text("A normal sync notices edits and deletions from the last 30 days. This one checks everything.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            Section("Garmin") {
                if model.phase == .ready {
                    LabeledContent("Status") {
                        Text(model.isDemo ? "Demo data" : "Connected").accessibilityIdentifier("connection-status")
                    }
                    Button("Disconnect", role: .destructive) { asksToDisconnect = true }
                        .accessibilityIdentifier("disconnect")
                } else {
                    Text("Not connected")
                }
                Text("Your key is in this device's Keychain. Activities stay on this device.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Disconnect from Garmin?", isPresented: $asksToDisconnect, titleVisibility: .visible) {
            Button("Disconnect and delete", role: .destructive) {
                Task {
                    do { try await model.disconnect() } catch { disconnectFailed = true }
                }
            }
        } message: {
            Text("The key and all activities on this device are deleted. Your Garmin account is not touched.")
        }
        .alert("Some data could not be deleted", isPresented: $disconnectFailed) {}
    }
}

private struct LanguageSection: View {
    @State private var language = AppLanguage.chosen
    @State private var hasChanged = false

    var body: some View {
        Section("Language") {
            Picker("Language", selection: $language) {
                Text("Same as the system").tag(AppLanguage.system)
                Text(verbatim: "Türkçe").tag(AppLanguage.turkish)
                Text(verbatim: "English").tag(AppLanguage.english)
            }
            .accessibilityIdentifier("language")
            if hasChanged {
                Text("The new language shows when Kulvar is opened again.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityIdentifier("language-note")
                #if os(macOS)
                    Button("Reopen now", action: reopen)
                #endif
            }
        }
        .onChange(of: language) {
            language.choose()
            hasChanged = true
        }
    }

    #if os(macOS)
        private func reopen() {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
                guard error == nil else { return }
                Task { @MainActor in NSApp.terminate(nil) }
            }
        }
    #endif
}
