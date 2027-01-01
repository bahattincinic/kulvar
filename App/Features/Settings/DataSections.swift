import KulvarStorage
import SwiftUI

/// Turns syncing through iCloud on and off. Absent in builds that have no iCloud.
struct CloudSection: View {
    var cloud: CloudSync
    @State private var asksToDelete = false
    @State private var hasFailed = false

    var body: some View {
        if cloud.isOffered {
            Section("iCloud") {
                Toggle(
                    "Sync through iCloud",
                    isOn: Binding {
                        cloud.isOn
                    } set: {
                        if $0 { cloud.turnOn() } else { cloud.turnOff() }
                    }
                )
                .accessibilityIdentifier("cloud-sync")
                if cloud.isOn {
                    LabeledContent("Status") { status.accessibilityIdentifier("cloud-status") }
                    Button("Delete from iCloud…", role: .destructive) { asksToDelete = true }
                        .confirmationDialog("Delete Kulvar's data from iCloud?", isPresented: $asksToDelete, titleVisibility: .visible) {
                            Button("Turn off and delete", role: .destructive) {
                                Task { do { try await cloud.deleteFromCloud() } catch { hasFailed = true } }
                            }
                        } message: {
                            Text("Everything stays on your devices. Turn iCloud off on the others too, or they put theirs back.")
                        }
                        .alert("The data in iCloud could not be deleted", isPresented: $hasFailed) {}
                }
                Text(
                    "Keeps your goals, races, notes, gear, workouts and last used weights the same on your devices. Activities are never put in iCloud: every device reads them from their source."
                )
                .settingsNote()
            }
        }
    }

    @ViewBuilder private var status: some View {
        switch cloud.status {
        case .waiting: Text("Waiting for iCloud")
        case .done(let date): Text("Up to date, \(date.formatted(date: .omitted, time: .shortened))")
        case .noAccount: Text("Sign in to iCloud in the system settings, and turn iCloud Drive on.")
        case .failed: Text("Did not work. Kulvar tries again with the next change.")
        }
    }
}

/// One file with everything, to keep or to take to another device.
struct TransferSection: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(TransferService.self) private var transfer
    @State private var takesActivities = true
    @State private var exported: URL?
    @State private var showsExported = false
    @State private var isChoosing = false
    @State private var chosen: URL?
    @State private var hasFailed = false

    var body: some View {
        if sessions.phase == .ready {
            Section("Export and import") {
                if transfer.canExportActivities {
                    Toggle("Include activities and their recordings", isOn: $takesActivities).accessibilityIdentifier("export-activities")
                }
                if let progress = transfer.progress {
                    ProgressView(value: progress)
                } else {
                    Button("Export…", action: export).accessibilityIdentifier("export-data")
                        #if os(iOS)
                            .sheet(isPresented: $showsExported) { if let exported { ShareFile(url: exported).ignoresSafeArea() } }
                        #else
                            .fileMover(isPresented: $showsExported, file: exported) { if case .failure = $0 { hasFailed = true } }
                        #endif
                    Button("Import…") { isChoosing = true }.accessibilityIdentifier("import-data")
                        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.kulvarBackup, .zip, .data]) {
                            if case .success(let url) = $0 { chosen = url }
                        }
                        .alert("The file could not be made", isPresented: $hasFailed) {
                        } message: {
                            Text("Check that there is enough space on this device.")
                        }
                }
                Text(note).settingsNote()
            }
            .modifier(ImportQuestion(file: $chosen))
        }
    }

    private var note: LocalizedStringResource {
        sessions.source == .health
            ? "The file has your goals, races, notes, gear, workouts and the order of your cards. Your activities stay in Apple Health. Keep it in a safe place: it is not encrypted."
            : "The file has your goals, races, notes, gear, workouts and the order of your cards. Send it to your other device and open it there. Keep it in a safe place: it is not encrypted, and recordings show where you were."
    }

    private func export() {
        Task {
            do {
                exported = try await transfer.makeTransferFile(withActivities: takesActivities)
                showsExported = true
            } catch { hasFailed = true }
        }
    }
}

#if os(iOS)
    /// AirDrop, Files and whatever else takes a file.
    private struct ShareFile: UIViewControllerRepresentable {
        var url: URL

        func makeUIViewController(context: Context) -> UIActivityViewController {
            UIActivityViewController(activityItems: [url], applicationActivities: nil)
        }

        func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
    }
#endif

/// Says what is in a file before anything of it is taken over.
struct ImportQuestion: ViewModifier {
    @Binding var file: URL?
    @Environment(SessionStore.self) private var sessions
    @Environment(TransferService.self) private var transfer
    @State private var offer: (file: URL, contents: TransferFile.Contents)?
    @State private var outcome: Outcome?

    private enum Outcome {
        case done(new: Int), unreadable, tooNew, failed

        var title: LocalizedStringResource {
            switch self {
            case .done: "Everything was imported"
            case .unreadable, .tooNew: "This file could not be opened"
            case .failed: "The import did not finish"
            }
        }

        var message: LocalizedStringResource {
            switch self {
            case .done(let new): new == 0 ? "No activity was new." : "New activities: \(new)"
            case .unreadable: "It is not an export of Kulvar, or it is damaged."
            case .tooNew: "It was made by a newer version. Update Kulvar on this device first."
            case .failed: "Check that there is enough space, and import the file again. What is here already is not taken twice."
            }
        }
    }

    func body(content: Content) -> some View {
        content
            .task(id: file) {
                guard let url = file else { return }
                do {
                    offer = try await transfer.openTransferFile(url)
                } catch TransferFile.Failure.tooNew {
                    outcome = .tooNew
                } catch {
                    outcome = .unreadable
                }
                file = nil
            }
            // Each on a view of its own, so that they do not get in each other's way.
            .background {
                Color.clear.alert(
                    "Import this file?",
                    isPresented: Binding {
                        offer != nil
                    } set: {
                        if !$0 { offer = nil }
                    }, presenting: offer
                ) { offer in
                    Button("Import") { take(offer) }.accessibilityIdentifier("confirm-import")
                    Button("Cancel", role: .cancel) { try? FileManager.default.removeItem(at: offer.file) }
                } message: {
                    Text(description($0.contents))
                }
            }
            .background {
                Color.clear.alert(
                    outcome.map { Text($0.title) } ?? Text(verbatim: ""),
                    isPresented: Binding {
                        outcome != nil
                    } set: {
                        if !$0 { outcome = nil }
                    },
                    presenting: outcome
                ) { _ in
                } message: {
                    Text($0.message)
                }
            }
    }

    private func take(_ offer: (file: URL, contents: TransferFile.Contents)) {
        Task {
            do {
                outcome = .done(new: try await transfer.importTransferFile(offer.file, offer.contents))
            } catch {
                outcome = .failed
            }
            try? FileManager.default.removeItem(at: offer.file)
        }
    }

    private func description(_ contents: TransferFile.Contents) -> String {
        var counts: [PersonalData.Kind: Int] = [:]
        for key in contents.items.keys { if let kind = PersonalData.Kind(key: key) { counts[kind, default: 0] += 1 } }
        func line(_ title: LocalizedStringResource, _ count: Int?) -> String? {
            count.map { "\(String(localized: title)): \($0.formatted())" }
        }
        var lines = [
            contents.made.formatted(date: .long, time: .shortened),
            line("Goals", counts[.goal]), line("Races", counts[.race]), line("Workouts", counts[.workout]),
            line("Gear", counts[.gear]), line("Notes and choices for activities", counts[.note]),
            line("Weights", counts[.bodyWeight]),
            line("Activities", contents.activityCount > 0 ? contents.activityCount : nil),
        ].compactMap(\.self)
        if contents.activityCount > 0, !transfer.canImportActivities(of: contents) {
            lines.append(String(localized: "The activities are left out, because they come from another source than those on this device."))
        }
        if sessions.isDemo {
            lines.append(String(localized: "This is the demo, which forgets everything when Kulvar is closed. Connect a source first to keep what you import."))
        }
        lines.append(String(localized: "Nothing here is deleted. Where both have the same item, the one in the file is taken."))
        return lines.joined(separator: "\n")
    }
}
