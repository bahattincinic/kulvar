import KulvarModel
import SwiftUI

extension View {
    /// The explanation under a setting. A Mac's caption is too small to read a sentence in.
    func settingsNote() -> some View {
        #if os(macOS)
            font(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
        #else
            font(.caption).foregroundStyle(Theme.secondary)
        #endif
    }
}

struct AppearanceSection: View {
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some View {
        Section("Appearance") {
            Picker("Theme", selection: $appearance) {
                Text("Same as the system").tag(Appearance.system)
                Text("Light").tag(Appearance.light)
                Text("Dark").tag(Appearance.dark)
            }
            .accessibilityIdentifier("appearance")
        }
    }
}

struct SyncSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage(FilePolicy.storageKey) private var filePolicy = FilePolicy.platformDefault
    @AppStorage(AutoSync.storageKey) private var syncsAutomatically = true

    var body: some View {
        Section("Sync") {
            if model.source == .health {
                Toggle("Look for new workouts while Kulvar is open", isOn: $syncsAutomatically)
                Button("Read all workouts again") { model.sync(full: true) }
                    .disabled(!model.canSync)
                Text("Works out zones, records and climbs once more for every workout. Needed only when something looks wrong.")
                    .settingsNote()
            } else {
                Toggle("Sync every hour while Kulvar is open", isOn: $syncsAutomatically)
                // Polar's reports need every file, so there is nothing to choose.
                if model.source == .garmin {
                    Picker("Maps and charts", selection: $filePolicy) {
                        Text("Download all").tag(FilePolicy.all)
                        Text("When an activity is opened").tag(FilePolicy.whenOpened)
                    }
                }
                Button("Sync all history again") { model.sync(full: true) }
                    .disabled(!model.canSync)
                Text("A normal sync notices edits and deletions from the last 30 days. This one checks everything.")
                    .settingsNote()
            }
        }
    }
}

/// Where the training comes from, and the way out.
struct SourceSection: View {
    @Environment(AppModel.self) private var model
    @State private var asksToDisconnect = false
    @State private var asksToSwitch = false
    @State private var disconnectFailed = false
    @State private var switchFailed = false

    var body: some View {
        Section("Training source") {
            if model.phase == .ready {
                LabeledContent(model.source.name) {
                    Text(model.isDemo ? "Demo data" : "Connected").accessibilityIdentifier("connection-status")
                }
                Button("Disconnect", role: .destructive) { asksToDisconnect = true }
                    .accessibilityIdentifier("disconnect")
            } else {
                Text("Not connected")
            }
            switch model.source {
            case .health:
                Text("Kulvar only reads from Apple Health and never writes to it. Zones are counted from your maximum heart rate, estimated from your date of birth. To change what Kulvar may read, open the Health app, tap your picture, then Apps, Kulvar.")
                    .settingsNote()
            case .garmin:
                Text("Your key is in this device's Keychain. Activities stay on this device.").settingsNote()
            case .polar:
                Text("Your Polar client is in this device's Keychain. Activities stay on this device. Training data comes from Polar Flow.").settingsNote()
            }
            #if os(iOS)
                if model.phase == .ready, model.source == .garmin {
                    Button("Switch to Apple Health") { asksToSwitch = true }
                        .accessibilityIdentifier("switch-to-health")
                    Text("Shows the workouts of your Apple Watch and of other apps instead. Kulvar uses one source at a time, because Garmin Connect also writes to Apple Health.")
                        .settingsNote()
                } else {
                    Text("Kulvar uses one source at a time. To change it, disconnect and choose again.").settingsNote()
                }
            #else
                Text("Apple Health can be the source on an iPhone or iPad. A Mac has no Apple Health data for apps to read.").settingsNote()
            #endif
        }
        .confirmationDialog(
            disconnectTitle, isPresented: $asksToDisconnect,
            titleVisibility: .visible
        ) {
            Button("Disconnect and delete", role: .destructive) {
                Task {
                    do { try await model.disconnect() } catch { disconnectFailed = true }
                }
            }
        } message: {
            Text(disconnectMessage)
        }
        .alert("Some data could not be deleted", isPresented: $disconnectFailed) {}
        #if os(iOS)
            .confirmationDialog("Switch to Apple Health?", isPresented: $asksToSwitch, titleVisibility: .visible) {
                Button("Switch and delete Garmin data", role: .destructive) {
                    Task {
                        do { try await model.switchToHealth() } catch { switchFailed = true }
                    }
                }
            } message: {
                Text("The key and all activities on this device are deleted, then your workouts are read from Apple Health. Goals and races stay. Your Garmin account is not touched.")
            }
            .alert("Apple Health could not be opened", isPresented: $switchFailed) {}
        #endif
    }

    private var disconnectTitle: LocalizedStringResource {
        switch model.source {
        case .garmin: "Disconnect from Garmin?"
        case .health: "Disconnect from Apple Health?"
        case .polar: "Disconnect from Polar?"
        }
    }

    private var disconnectMessage: LocalizedStringResource {
        switch model.source {
        case .garmin: "The key and all activities on this device are deleted. Your Garmin account and backup folder are not touched."
        case .health: "All activities in Kulvar are deleted. Nothing changes in Apple Health."
        case .polar: "The client and all activities on this device are deleted. Your Polar account and backup folder are not touched."
        }
    }
}

/// What the App Store wants to be found inside the app too: the privacy policy, and a way to ask.
struct AboutSection: View {
    var body: some View {
        Section("About Kulvar") {
            Link("Privacy policy", destination: page("privacy")).accessibilityIdentifier("privacy-policy")
            Link("Help and contact", destination: page("support"))
            LabeledContent("Version") {
                Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            }
        }
    }

    private func page(_ name: String) -> URL {
        let folder = Bundle.main.preferredLocalizations.first == "tr" ? "tr/" : ""
        return URL(string: "https://bahattincinic.github.io/kulvar/\(folder)\(name).html")!
    }
}

struct LanguageSection: View {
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
                    .settingsNote()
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
