import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(FilePolicy.storageKey) private var filePolicy = FilePolicy.platformDefault
    @AppStorage(AutoSync.storageKey) private var syncsAutomatically = true
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system
    @State private var asksToDisconnect = false
    @State private var disconnectFailed = false

    var body: some View {
        Form {
            LanguageSection()
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    Text("Same as the system").tag(Appearance.system)
                    Text("Light").tag(Appearance.light)
                    Text("Dark").tag(Appearance.dark)
                }
                .accessibilityIdentifier("appearance")
            }
            Section("Sync") {
                Toggle("Sync every hour while Kulvar is open", isOn: $syncsAutomatically)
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
            #if os(macOS)
                AISection(access: model.aiAccess)
                BackupSection(backup: model.backup)
                UpdateSection()
            #endif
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
            Text("The key and all activities on this device are deleted. Your Garmin account and backup folder are not touched.")
        }
        .alert("Some data could not be deleted", isPresented: $disconnectFailed) {}
    }
}

#if os(macOS)
    private struct BackupSection: View {
        @Environment(AppModel.self) private var model
        var backup: Backup
        @State private var isChoosing = false
        @State private var hasFailed = false

        var body: some View {
            Section("Backup") {
                if backup.isOn {
                    LabeledContent("Folder") {
                        Text(backup.folder?.lastPathComponent ?? "–").lineLimit(1).truncationMode(.middle)
                    }
                    switch backup.status {
                    case .waiting: Text("Files are copied with every sync.").foregroundStyle(Theme.secondary)
                    case .done(let files): Text("\(files) activities in the folder").foregroundStyle(Theme.secondary)
                    case .unreachable:
                        Label(
                            "The folder cannot be reached, so nothing is being backed up. Connect its disk or choose another.",
                            systemImage: "exclamationmark.triangle.fill")
                    }
                    HStack {
                        if let folder = backup.folder {
                            Button("Show in Finder") { NSWorkspace.shared.open(folder) }
                        }
                        Button("Change…") { isChoosing = true }
                        Button("Turn off") { backup.turnOff() }
                    }
                } else {
                    Button("Choose a backup folder…") { isChoosing = true }.disabled(model.isDemo)
                }
                Text("Every original file is copied there under its date and name. Kulvar never deletes from this folder.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
                do {
                    try backup.choose(try result.get())
                    Task { await model.backUp() }
                } catch {
                    hasFailed = true
                }
            }
            .alert("This folder cannot be used", isPresented: $hasFailed) {}
        }
    }

    private struct UpdateSection: View {
        @Environment(Updater.self) private var updater

        var body: some View {
            @Bindable var updater = updater
            Section("Updates") {
                Toggle("Check for new versions automatically", isOn: $updater.checksAutomatically)
                LabeledContent("Version") {
                    Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
                }
                Button("Check now") { updater.check() }
            }
        }
    }
#endif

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
