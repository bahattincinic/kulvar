import SwiftUI

/// The cloud in the top bar: how the sync stands at a glance, and what can be done about it once it is opened.
struct SyncButton: View {
    @Environment(SyncCoordinator.self) private var sync
    @State private var isOpen = false

    var body: some View {
        Button {
            isOpen = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .foregroundStyle(hasFailed ? Theme.heart : Theme.secondary)
                    .symbolEffect(.pulse, isActive: sync.isRunning)
                #if os(macOS)
                    if case .downloading(let done, let total) = sync.status {
                        Text(verbatim: "\(Format.whole(Double(done))) / \(Format.whole(Double(total)))")
                            .font(.caption).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                #endif
            }
            .frame(minHeight: 28)
            .contentShape(.rect)
        }
        .accessibilityLabel(Text("Sync"))
        .accessibilityIdentifier(sync.isRunning ? "syncing" : "synced")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 14) {
                SyncStatusView()
                if sync.isRunning {
                    Button("Stop sync", systemImage: "stop.fill") { sync.cancel() }
                        .accessibilityIdentifier("sync-stop")
                } else {
                    Button("Sync now", systemImage: "arrow.triangle.2.circlepath") { sync.start() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("sync")
                }
            }
            .padding(18)
            .frame(width: 290, alignment: .leading)
            .presentationCompactAdaptation(.popover)
        }
    }

    private var hasFailed: Bool { if case .failed = sync.status { true } else { false } }

    private var symbol: String {
        if hasFailed { return "exclamationmark.icloud" }
        return sync.isRunning ? "arrow.triangle.2.circlepath.icloud" : "checkmark.icloud"
    }
}

private struct SyncStatusView: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(SyncCoordinator.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch sync.status {
            case .idle:
                if sessions.isDemo { Text("Demo data").fontWeight(.semibold) }
                if let date = sync.lastSync {
                    Text("Synced \(date.formatted(date: .abbreviated, time: .shortened))")
                        .accessibilityIdentifier("sync-done")
                } else {
                    Text("Not synced yet")
                }
                if let files = sync.unfinishedFiles {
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
                Text(failure.message(for: sessions.source)).accessibilityIdentifier("sync-failed")
            }
        }
        .font(.subheadline)
        .monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
