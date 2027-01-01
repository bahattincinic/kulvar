import KulvarStats
import SwiftUI

/// What a page of the watch app can be about.
enum WatchPage: String, CaseIterable, Identifiable {
    case week, latest, form, goals, race, rhythm, year, intensity, recovery, weight

    static let standard: [WatchPage] = [.week, .latest, .form, .goals, .race, .rhythm]

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .week: "This week"
        case .latest: "Last session"
        case .form: "Form"
        case .goals: "Goals"
        case .race: "Next race"
        case .rhythm: "Consistency"
        case .year: "This year"
        case .intensity: "Easy and hard"
        case .recovery: .recovery
        case .weight: .bodyWeight
        }
    }

    var symbol: String {
        switch self {
        case .week: "stopwatch"
        case .latest: "checkmark.circle"
        case .form: "waveform.path.ecg"
        case .goals: "target"
        case .race: "flag.checkered"
        case .rhythm: "repeat"
        case .year: "chart.line.uptrend.xyaxis"
        case .intensity: "gauge.with.dots.needle.50percent"
        case .recovery: "moon.zzz.fill"
        case .weight: "scalemass.fill"
        }
    }

    /// Pages with nothing on them are passed over, and come back by themselves.
    func hasContent(_ digest: TrainingDigest, now: Date) -> Bool {
        switch self {
        case .week, .latest, .rhythm, .year: true
        case .form: digest.load != nil
        case .goals: !digest.goals.isEmpty
        case .race: !digest.races.upcoming(now: now).isEmpty
        case .intensity: digest.intensity != nil
        case .recovery: !digest.recovery(now: now).isEmpty
        case .weight: digest.weight != nil
        }
    }

    /// What has to be done on the iPhone for this page.
    var need: LocalizedStringResource {
        switch self {
        case .goals: "Set a goal on your iPhone"
        case .race: "Add a race on your iPhone"
        case .recovery, .weight: "Turn it on in the settings on your iPhone"
        default: "Nothing to show yet"
        }
    }
}

/// The chosen pages and their order. They belong to this watch: the iPhone has cards of its own.
@MainActor @Observable
final class PageLayout {
    private static let key = "watchPages"
    private(set) var pages: [WatchPage]

    init() { pages = UserDefaults.standard.stringArray(forKey: Self.key)?.compactMap(WatchPage.init) ?? WatchPage.standard }

    var others: [WatchPage] { WatchPage.allCases.filter { !pages.contains($0) } }

    func add(_ page: WatchPage) {
        pages.append(page)
        store()
    }

    func remove(_ page: WatchPage) {
        pages.removeAll { $0 == page }
        store()
    }

    func move(from offsets: IndexSet, to offset: Int) {
        pages.move(fromOffsets: offsets, toOffset: offset)
        store()
    }

    private func store() { UserDefaults.standard.set(pages.map(\.rawValue), forKey: Self.key) }
}

/// The way to the editor, after the last page.
struct CustomizePage: View {
    var edit: () -> Void

    var body: some View {
        PageFrame("Customize", color: Theme.secondary) {
            Spacer(minLength: 0)
            Text("Choose what you see here, and in what order.").font(.footnote).foregroundStyle(Theme.secondary)
            Spacer(minLength: 8)
            Button(action: edit) { Label("Edit pages", systemImage: "slider.horizontal.3").lineLimit(1).minimumScaleFactor(0.6) }.tint(Theme.brand)
            Spacer(minLength: 0)
        }
    }
}

/// Tap to add or remove, hold and drag to order.
struct PageEditor: View {
    var layout: PageLayout
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(layout.pages) { page in
                        row(page, "minus.circle.fill", Theme.secondary) { layout.remove(page) }
                            .accessibilityHint("Removes the page")
                    }
                    .onMove { layout.move(from: $0, to: $1) }
                } header: {
                    Text("Shown")
                } footer: {
                    if layout.pages.count > 1 { Text("Hold and drag to change the order.") }
                }
                if !layout.others.isEmpty {
                    Section("Can be added") {
                        ForEach(layout.others) { page in
                            row(page, "plus.circle.fill", Theme.good) { layout.add(page) }.accessibilityHint("Adds the page")
                        }
                    }
                }
            }
            .navigationTitle("Pages")
        }
    }

    private func row(_ page: WatchPage, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation { action() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: page.symbol).font(.footnote).foregroundStyle(Theme.brand).frame(width: 20)
                VStack(alignment: .leading, spacing: 0) {
                    Text(page.title).lineLimit(1).minimumScaleFactor(0.55)
                    if !page.hasContent(digest, now: now) { Text(page.need).font(.caption2).foregroundStyle(Theme.secondary) }
                }
                Spacer(minLength: 2)
                Image(systemName: symbol).foregroundStyle(color)
            }
        }
    }
}
