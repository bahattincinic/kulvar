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
    @Environment(SessionStore.self) private var sessions
    @Environment(SyncCoordinator.self) private var sync
    @AppStorage(FilePolicy.storageKey) private var filePolicy = FilePolicy.platformDefault
    @AppStorage(AutoSync.storageKey) private var syncsAutomatically = true

    var body: some View {
        Section("Sync") {
            if sessions.source == .health {
                Toggle("Look for new workouts while Kulvar is open", isOn: $syncsAutomatically)
                Button("Read all workouts again") { sync.start(full: true) }
                    .disabled(!sync.canStart)
                Text("Works out zones, records and climbs once more for every workout. Needed only when something looks wrong.")
                    .settingsNote()
            } else {
                Toggle("Sync every hour while Kulvar is open", isOn: $syncsAutomatically)
                // Polar's reports need every file, so there is nothing to choose.
                if sessions.source == .garmin {
                    Picker("Maps and charts", selection: $filePolicy) {
                        Text("Download all").tag(FilePolicy.all)
                        Text("When an activity is opened").tag(FilePolicy.whenOpened)
                    }
                }
                Button("Sync all history again") { sync.start(full: true) }
                    .disabled(!sync.canStart)
                Text("A normal sync notices edits and deletions from the last 30 days. This one checks everything.")
                    .settingsNote()
            }
        }
    }
}

/// Where the training comes from, and the way out.
struct SourceSection: View {
    @Environment(SessionStore.self) private var sessions
    @State private var asksToDisconnect = false
    @State private var disconnectFailed = false

    var body: some View {
        Section("Training source") {
            if sessions.phase == .ready {
                LabeledContent(sessions.source.name) {
                    Text(sessions.isDemo ? "Demo data" : "Connected").accessibilityIdentifier("connection-status")
                }
                Button("Disconnect", role: .destructive) { asksToDisconnect = true }
                    .accessibilityIdentifier("disconnect")
                    // On the button: a section gives the question the capitals of its header.
                    .confirmationDialog(
                        disconnectTitle, isPresented: $asksToDisconnect,
                        titleVisibility: .visible
                    ) {
                        Button("Disconnect and delete", role: .destructive) {
                            Task {
                                do { try await sessions.disconnect() } catch { disconnectFailed = true }
                            }
                        }
                    } message: {
                        Text(disconnectMessage)
                    }
            } else {
                Text("Not connected")
            }
            switch sessions.source {
            case .health:
                Text(
                    "Kulvar reads your training from Apple Health and changes nothing there. Zones are counted from your maximum heart rate, estimated from your date of birth. To change what Kulvar may read, open the Health app, tap your picture, then Apps, Kulvar."
                )
                .settingsNote()
            case .garmin:
                Text("Your key is in this device's Keychain. Activities stay on this device.").settingsNote()
            case .polar:
                Text("Your Polar client is in this device's Keychain. Activities stay on this device. Training data comes from Polar Flow.").settingsNote()
            }
        }
        .alert("Some data could not be deleted", isPresented: $disconnectFailed) {}
    }

    private var disconnectTitle: LocalizedStringResource {
        switch sessions.source {
        case .garmin: "Disconnect from Garmin?"
        case .health: "Disconnect from Apple Health?"
        case .polar: "Disconnect from Polar?"
        }
    }

    private var disconnectMessage: LocalizedStringResource {
        switch sessions.source {
        case .garmin: "The key and all activities on this device are deleted. Your Garmin account and backup folder are not touched."
        case .health: "All activities in Kulvar are deleted. Nothing changes in Apple Health."
        case .polar: "The client and all activities on this device are deleted. Your Polar account and backup folder are not touched."
        }
    }
}

/// The way from one source to another. Goals and races stay, which disconnecting by hand does not say.
struct SwitchSourceSection: View {
    @Environment(SessionStore.self) private var sessions

    var body: some View {
        if sessions.phase == .ready {
            Section("Change the source") {
                ForEach(sessions.otherSources) { SwitchSourceButton(source: $0) }
                Text("Kulvar uses one source at a time. The activities on this device are replaced by those of the new source. Goals, races and the workouts you made stay.")
                    .settingsNote()
                #if os(macOS)
                    Text("Apple Health can be the source on an iPhone or iPad. A Mac has no Apple Health data for apps to read.").settingsNote()
                #endif
            }
        }
    }
}

/// Has its sheet and question on itself: a section hands them to each of its rows, and then none opens.
private struct SwitchSourceButton: View {
    var source: Source
    @Environment(SessionStore.self) private var sessions
    @State private var isAsked = false
    @State private var hasFailed = false

    var body: some View {
        let button = Button("Switch to \(source.name)") { isAsked = true }
            .accessibilityIdentifier("switch-to-\(source.rawValue)")
        switch source {
        case .garmin: button.sheet(isPresented: $isAsked) { GarminSetup() }
        case .polar: button.sheet(isPresented: $isAsked) { PolarSetup() }
        case .health:
            #if os(iOS)
                button
                    .confirmationDialog("Switch to Apple Health?", isPresented: $isAsked, titleVisibility: .visible) {
                        Button("Switch and delete activities", role: .destructive) {
                            Task {
                                do { try await sessions.connectHealth() } catch { hasFailed = true }
                            }
                        }
                    } message: {
                        Text(
                            "All activities on this device are deleted, then your workouts are read from Apple Health. Goals, races and the workouts you made stay. Nothing is deleted at \(sessions.source.name)."
                        )
                    }
                    .alert("Apple Health could not be opened", isPresented: $hasFailed) {}
            #endif
        }
    }
}

/// Says what a new source costs, where it is about to be connected.
struct ReplacementNote: View {
    var source: Source
    @Environment(SessionStore.self) private var sessions

    var body: some View {
        if sessions.phase == .ready {
            Label {
                Text("Once \(source.name) is connected, the activities on this device are deleted and read again from there. Goals, races and the workouts you made stay.")
            } icon: {
                Image(systemName: "arrow.triangle.2.circlepath")
            }
            .font(.callout)
            .foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("replacement-note")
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
