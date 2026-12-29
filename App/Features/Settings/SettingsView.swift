import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(FilePolicy.storageKey) private var filePolicy = FilePolicy.platformDefault
    @State private var asksToDisconnect = false
    @State private var disconnectFailed = false

    var body: some View {
        Form {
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
