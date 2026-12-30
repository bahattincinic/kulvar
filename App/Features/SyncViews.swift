import SwiftUI

/// The cloud in the top bar: how the sync stands at a glance, and what can be done about it once it is opened.
struct SyncButton: View {
    @Environment(AppModel.self) private var model
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .foregroundStyle(hasFailed ? Theme.heart : Theme.secondary)
                    .symbolEffect(.pulse, isActive: model.isSyncing)
                #if os(macOS)
                    if case .downloading(let done, let total) = model.syncStatus {
                        Text(verbatim: "\(Format.whole(Double(done))) / \(Format.whole(Double(total)))")
                            .font(.caption).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                #endif
            }
            .frame(minHeight: 28)
            .contentShape(.rect)
        }
        .accessibilityLabel(Text("Sync"))
        .accessibilityIdentifier(model.isSyncing ? "syncing" : "synced")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 14) {
                SyncStatusView()
                if model.isSyncing {
                    Button("Stop sync", systemImage: "stop.fill") { model.stopSync() }
                        .accessibilityIdentifier("sync-stop")
                } else {
                    Button("Sync now", systemImage: "arrow.triangle.2.circlepath") { model.sync() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("sync")
                }
            }
            .padding(18)
            .frame(width: 290, alignment: .leading)
            .presentationCompactAdaptation(.popover)
        }
    }

    private var hasFailed: Bool { if case .failed = model.syncStatus { true } else { false } }

    private var symbol: String {
        if hasFailed { return "exclamationmark.icloud" }
        return model.isSyncing ? "arrow.triangle.2.circlepath.icloud" : "checkmark.icloud"
    }
}

private struct SyncStatusView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch model.syncStatus {
            case .idle:
                if model.isDemo { Text("Demo data").fontWeight(.semibold) }
                if let date = model.lastSync {
                    Text("Synced \(date.formatted(date: .abbreviated, time: .shortened))")
                        .accessibilityIdentifier("sync-done")
                } else {
                    Text("Not synced yet")
                }
                if let files = model.unfinishedFiles {
                    Text("Maps and charts: \(files.downloaded) of \(files.total). The next sync goes on from here.")
                }
            case .readingList(let count):
                ProgressView().progressViewStyle(.linear)
                Text("Reading activities: \(count)")
            case .downloading(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                Text("Downloading maps and charts: \(done) of \(total)")
            case .readingDetails(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                Text("Reading heart rate and distances: \(done) of \(total)")
            case .failed(let failure):
                Text(failure.message(for: model.source)).accessibilityIdentifier("sync-failed")
            }
        }
        .font(.subheadline)
        .monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
