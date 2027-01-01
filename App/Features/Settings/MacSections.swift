#if os(macOS)
    import SwiftUI

    struct BackupSection: View {
        @Environment(SessionStore.self) private var sessions
        @Environment(SyncCoordinator.self) private var sync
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
                    Button("Choose a backup folder…") { isChoosing = true }.disabled(sessions.isDemo)
                }
                Text("Every original file is copied there under its date and name. Kulvar never deletes from this folder.")
                    .settingsNote()
            }
            .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
                do {
                    try backup.choose(try result.get())
                    Task { await sync.backUp() }
                } catch {
                    hasFailed = true
                }
            }
            .alert("This folder cannot be used", isPresented: $hasFailed) {}
        }
    }

    struct UpdateSection: View {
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
