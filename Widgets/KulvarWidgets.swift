import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

@main
struct KulvarWidgets: WidgetBundle {
    init() {
        // The app can be set to another language than the system. The widgets are a program of their own and follow it.
        if let language = WidgetFile.read()?.language, Bundle.main.preferredLocalizations.first != language {
            UserDefaults.standard.set([language], forKey: "AppleLanguages")
        }
    }

    var body: some Widget {
        WeekWidget()
        FormWidget()
        RaceWidget()
        GoalsWidget()
        YearWidget()
    }
}

struct DigestEntry: TimelineEntry {
    var date: Date
    var digest: TrainingDigest?

    /// The entry's moment in the time activities are kept in.
    var now: Date { Calendar.trainingNow(date) }
}

/// Shows what the app last saved. A new day changes the week, the form and every pace, so each midnight has its own entry.
struct DigestProvider: TimelineProvider {
    func placeholder(in context: Context) -> DigestEntry { DigestEntry(date: .now, digest: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (DigestEntry) -> Void) {
        let digest = WidgetFile.read()
        completion(DigestEntry(date: .now, digest: context.isPreview ? digest ?? .sample : digest))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DigestEntry>) -> Void) {
        let digest = WidgetFile.read()
        let today = Calendar.current.startOfDay(for: .now)
        let midnights = (1...3).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        completion(
            Timeline(entries: ([.now] + midnights).map { DigestEntry(date: $0, digest: digest) }, policy: .atEnd))
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "overview") { WeekWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("This week")
        .description("Every sport in its lane, against the same days of last week.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct FormWidget: Widget {
    #if os(iOS)
        private let families: [WidgetFamily] = [.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]
    #else
        private let families: [WidgetFamily] = [.systemSmall]
    #endif

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "form", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "form") { FormWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("Form")
        .description("Whether to go hard or rest today.")
        .supportedFamilies(families)
    }
}

struct RaceWidget: Widget {
    #if os(iOS)
        private let families: [WidgetFamily] = [.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]
    #else
        private let families: [WidgetFamily] = [.systemSmall]
    #endif

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "race", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "overview") { RaceWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("Next race")
        .description("The days left until your next race.")
        .supportedFamilies(families)
    }
}

struct GoalsWidget: Widget {
    #if os(iOS)
        private let families: [WidgetFamily] = [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular]
    #else
        private let families: [WidgetFamily] = [.systemSmall, .systemMedium]
    #endif

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "goals", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "overview") { GoalsWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("Goals")
        .description("How far you are, and whether you are on pace.")
        .supportedFamilies(families)
    }
}

struct YearWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "year", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "compare") { YearWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("This year")
        .description("The distance so far, ahead of last year or behind it.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
