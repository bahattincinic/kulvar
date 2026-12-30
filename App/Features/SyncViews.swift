import SwiftUI

struct SyncButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.isSyncing {
            Button("Stop sync", systemImage: "stop.fill") { model.stopSync() }
                .accessibilityIdentifier("sync-stop")
        } else {
            Button("Sync", systemImage: "arrow.triangle.2.circlepath") { model.sync() }
                .help("Fetch new activities from Garmin")
                .accessibilityIdentifier("sync")
        }
    }
}

struct SyncStatusView: View {
    @Environment(AppModel.self) private var model
    var hidesWhenIdle = false

    var body: some View {
        if !(hidesWhenIdle && model.syncStatus == .idle) {
            VStack(alignment: .leading, spacing: 6) {
                switch model.syncStatus {
                case .idle:
                    if model.isDemo { Text("Demo data").font(.caption.weight(.semibold)) }
                    if let date = model.lastSync {
                        Text("Synced \(date.formatted(date: .abbreviated, time: .shortened))")
                            .accessibilityIdentifier("sync-done")
                    } else {
                        Text("Not synced yet")
                    }
                    if let files = model.unfinishedFiles {
                        Text("Maps and charts: \(files.downloaded) of \(files.total). The next sync goes on from here.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case .readingList(let count):
                    ProgressView().progressViewStyle(.linear)
                    Text("Reading activities: \(count)")
                case .downloading(let done, let total):
                    ProgressView(value: Double(done), total: Double(max(total, 1)))
                    Text("Downloading maps and charts: \(done) of \(total)")
                case .failed(let failure):
                    Label { Text(failure.message) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                        .foregroundStyle(Theme.text)
                        .accessibilityIdentifier("sync-failed")
                }
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(Theme.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(hidesWhenIdle ? 12 : 0)
        }
    }
}
