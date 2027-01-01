import Charts
import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

/// What all widgets share: the surface, the screen a tap opens, and what to show before there is any data.
struct WidgetFrame<Content: View>: View {
    var entry: DigestEntry
    var screen: String
    @ViewBuilder var content: (TrainingDigest) -> Content
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let digest = entry.digest, !digest.activities.isEmpty {
                content(digest)
            } else if family.isOnLockScreen {
                Image(systemName: "figure.run")
            } else {
                Text("Open Kulvar to connect your training.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .foregroundStyle(Theme.text)
        .widgetURL(URL(string: "\(WidgetFile.scheme)://\(screen)"))
        .containerBackground(for: .widget) {
            if !family.isOnLockScreen { Theme.card }
        }
    }
}

/// One lane: how far, with a mark for last week or an even pace.
struct LaneBar: View {
    var share: Double
    var mark: Double?
    var color: Color

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.groove).frame(height: 8)
                if share > 0 { Capsule().fill(color).frame(width: max(min(share, 1) * width, 8), height: 8).widgetAccentable() }
                if let mark, mark > 0 {
                    Capsule().fill(Theme.text).frame(width: 2.5, height: 14).offset(x: min(mark, 1) * width - 1.25)
                }
            }
            .frame(height: 14)
        }
        .frame(height: 14)
    }
}

struct WidgetTitle: View {
    private var text: Text

    init(_ key: LocalizedStringKey) { text = Text(key) }
    init(verbatim: String) { text = Text(verbatim: verbatim) }

    var body: some View { text.font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary) }
}

/// Says how old the numbers are, once they are too old to pass for today's.
struct Age: View {
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        if let updated = digest.updated.map({ Calendar.trainingNow($0) }), now.timeIntervalSince(updated) > 2 * 86_400 {
            Text("As of \(updated.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated)))")
                .font(.caption2.weight(.semibold))
        }
    }
}

extension WidgetFamily {
    var isMedium: Bool {
        #if os(watchOS)
            false
        #else
            self == .systemMedium
        #endif
    }

    var isOnLockScreen: Bool {
        #if os(iOS)
            [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(self)
        #elseif os(watchOS)
            true
        #else
            false
        #endif
    }
}
