import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// One subject to a page, turned with the crown. Which ones there are, and in what order, is up to whoever wears it.
struct WatchPages: View {
    var digest: TrainingDigest?
    @State private var layout = PageLayout()
    @State private var place = Place.page(.week)
    /// Asked for by a complication although it is not among the chosen ones.
    @State private var visitor: WatchPage?
    @State private var isEditing = false

    private enum Place: Hashable { case page(WatchPage), customize }

    var body: some View {
        if let digest, !digest.activities.isEmpty {
            // Days pass while the app stays open on the wrist.
            TimelineView(.everyMinute) { timeline in
                let now = Calendar.trainingNow(timeline.date)
                let shown = shown(digest, now: now)
                // A `ForEach` here, inside a `TimelineView`, has watchOS lay the pages out again without an end, at the
                // cost of the battery. Places that are always there do not.
                TabView(selection: $place) {
                    slot(0, shown, digest, now: now)
                    slot(1, shown, digest, now: now)
                    slot(2, shown, digest, now: now)
                    slot(3, shown, digest, now: now)
                    slot(4, shown, digest, now: now)
                    slot(5, shown, digest, now: now)
                    slot(6, shown, digest, now: now)
                    slot(7, shown, digest, now: now)
                    slot(8, shown, digest, now: now)
                    slot(9, shown, digest, now: now)
                    CustomizePage { isEditing = true }.tag(Place.customize)
                }
                .tabViewStyle(.verticalPage)
                .sheet(isPresented: $isEditing) { PageEditor(layout: layout, digest: digest, now: now) }
            }
            .foregroundStyle(Theme.text)
            .onOpenURL { open($0) }
            .onAppear {
                let settings = UserDefaults.standard
                if let first = settings.string(forKey: "page").flatMap(WatchPage.init) ?? layout.pages.first { place = .page(first) }
                isEditing = settings.bool(forKey: "edit")
            }
        } else {
            VStack(spacing: 12) {
                KMark().fill(Theme.brand).frame(width: 44, height: 39)
                Text("Open Kulvar on your iPhone to fill this in.")
                    .font(.footnote).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            }
            .padding()
        }
    }

    /// The chosen pages that have something on them.
    private func shown(_ digest: TrainingDigest, now: Date) -> [WatchPage] {
        (layout.pages + [visitor].compactMap { $0 }.filter { !layout.pages.contains($0) }).filter { $0.hasContent(digest, now: now) }
    }

    /// There are as many as there are kinds of pages.
    @ViewBuilder private func slot(_ index: Int, _ shown: [WatchPage], _ digest: TrainingDigest, now: Date) -> some View {
        if index < shown.count { content(shown[index], digest, now: now).tag(Place.page(shown[index])) }
    }

    private func open(_ url: URL) {
        let asked: WatchPage =
            switch url.host() {
            case "plan": url.query() == "race" ? .race : .goals
            case let name?: WatchPage(rawValue: name) ?? .week
            case nil: .week
            }
        visitor = layout.pages.contains(asked) ? nil : asked
        place = .page(asked)
    }

    @ViewBuilder private func content(_ page: WatchPage, _ digest: TrainingDigest, now: Date) -> some View {
        switch page {
        case .week: WeekPage(digest: digest, now: now)
        case .latest: if let activity = digest.latest { LatestPage(activity: activity, now: now) }
        case .form: if let day = digest.form(now: now) { FormPage(digest: digest, day: day, now: now) }
        case .goals: GoalsPage(digest: digest, now: now)
        case .race: if let race = digest.races.upcoming(now: now).first { RacePage(race: race, now: now) }
        case .rhythm: RhythmPage(digest: digest, now: now)
        case .year: YearPage(digest: digest, now: now)
        case .intensity: if let intensity = digest.intensity { IntensityPage(intensity: intensity) }
        case .recovery: RecoveryPage(readings: digest.recovery(now: now))
        case .weight: if let weight = digest.weight { WeightPage(weight: weight) }
        }
    }
}

struct PageFrame<Content: View>: View {
    private var title: LocalizedStringResource
    private var color: Color
    private var content: Content

    init(_ title: LocalizedStringResource, color: Color, @ViewBuilder content: () -> Content) {
        self.title = title
        self.color = color
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Clear of the round corners, and of the dots that count the pages.
                .padding(.leading, 8)
                .padding(.trailing, 14)
                .navigationTitle(Text(title))
                // A large title takes a third of a small watch, and long words two lines.
                .navigationBarTitleDisplayMode(.inline)
                .containerBackground(color.opacity(0.35).gradient, for: .navigation)
        }
        .containerBackground(color.opacity(0.35).gradient, for: .tabView)
    }
}
