import KulvarModel
import KulvarStats
import SwiftUI

/// The best ever in each distance, duration and power, next to this year and last year.
struct RecordsView: View {
    @Environment(AppModel.self) private var model
    @State private var sport: Sport?
    @State private var records: [Records.Record]?

    var body: some View {
        Page(title: "Records") {
            if model.activities.isEmpty {
                NoActivitiesView()
            } else if let records {
                let sports = Sport.allCases.filter { sport in records.contains { $0.kind.sport == sport } }
                SportFilter(selection: $sport, sports: sports)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 320), spacing: Theme.spacing, alignment: .top)], spacing: Theme.spacing
                ) {
                    ForEach(sports.filter { sport == nil || sport == $0 }) { sport in
                        RecordsCard(sport: sport, records: records.filter { $0.kind.sport == sport })
                    }
                }
                Text(model.source == .health
                    ? "Times and power are worked out from the distance and power Apple Health has for each workout."
                    : "Times and power come from what Garmin worked out for each activity. Older activities may have none.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 320)
            }
        }
        .task(id: model.activities) { records = await model.records() }
        .accessibilityIdentifier("screen-records")
    }
}

private struct RecordsCard: View {
    var sport: Sport
    var records: [Records.Record]
    private let year = Calendar.training.component(.year, from: Calendar.trainingNow())

    var body: some View {
        Card {
            CardHeader(sport.title, symbol: sport.symbol, color: Theme.color(sport))
            VStack(spacing: 0) {
                ForEach(records) { record in
                    NavigationLink(value: record.best.activity) { row(record) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("record")
                    if record.id != records.last?.id { Divider().overlay(Theme.line) }
                }
            }
        }
        .accessibilityRegion("records-\(sport.rawValue)")
    }

    private func row(_ record: Records.Record) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.kind.title)
                Text(Format.day(record.best.activity.localStart)).font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                FigureText(record.kind.format(record.best.value), size: 18)
                Text(isNew(record) ? String(localized: "Set this year") : years(record))
                    .font(.caption)
                    .foregroundStyle(isNew(record) ? Theme.accent : Theme.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .monospacedDigit()
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// The best of this year and last year: "2026 45:30 · 2025 46:10".
    private func years(_ record: Records.Record) -> String {
        [year, year - 1].compactMap { year in
            record.byYear[year].map { "\(year) \(record.kind.format($0.value))" }
        }.joined(separator: " · ")
    }

    private func isNew(_ record: Records.Record) -> Bool {
        record.byYear[year]?.activity.id == record.best.activity.id
    }
}

extension RecordKind {
    var title: String {
        switch measure {
        case .time(over: 21_098): String(localized: "Half marathon")
        case .time(over: 42_195): String(localized: "Marathon")
        case .time(let metres):
            sport == .swim ? Format.metres(Double(metres)) : "\((metres / 1000).formatted()) km"
        case .power(let seconds): String(localized: "Best \(Format.shortDuration(seconds)) power")
        case .distance: String(localized: "Longest distance")
        case .duration: String(localized: "Longest time")
        case .climb: String(localized: "Most climb")
        }
    }

    func format(_ value: Double) -> String {
        switch measure {
        case .time: Format.clock(value)
        case .power: "\(Format.whole(value)) W"
        case .distance: sport == .swim ? Format.metres(value) : Format.kilometres(value)
        case .duration: Format.hours(value)
        case .climb: Format.metres(value)
        }
    }
}
