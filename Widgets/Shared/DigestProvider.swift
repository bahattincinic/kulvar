import KulvarModel
import KulvarStats
import WidgetKit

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
