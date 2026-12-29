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
                ForEach(sports.filter { sport == nil || sport == $0 }) { sport in
                    RecordsCard(sport: sport, records: records.filter { $0.kind.sport == sport })
                }
                Text("Times and power come from what Garmin worked out for each activity. Older activities may have none.")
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
    @Environment(\.isWideLayout) private var isWide

    private let year = Calendar.training.component(.year, from: Calendar.trainingNow())

    var body: some View {
        Card(sport.title) {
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
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.kind.title).fontWeight(.medium)
                Text(Format.day(record.best.activity.localStart)).font(.caption).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isWide {
                yearly(record, year - 1)
                yearly(record, year)
            }
            VStack(alignment: .trailing, spacing: 3) {
                Text(record.kind.format(record.best.value))
                    .font(.figure(22))
                    .foregroundStyle(isNew(record) ? Theme.color(sport) : Theme.text)
                if isNew(record) {
                    Text("Set this year").font(.caption.weight(.semibold))
                } else if !isWide, let best = record.byYear[year] {
                    Text("\(record.kind.format(best.value)) this year").font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: isWide ? 170 : 150, alignment: .trailing)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
        }
        .monospacedDigit()
        .padding(.vertical, 11)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func isNew(_ record: Records.Record) -> Bool {
        record.byYear[year]?.activity.id == record.best.activity.id
    }

    private func yearly(_ record: Records.Record, _ year: Int) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(record.byYear[year].map { record.kind.format($0.value) } ?? "–")
            Text(verbatim: "\(year)").font(.caption).foregroundStyle(Theme.secondary)
        }
        .frame(width: 110, alignment: .trailing)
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
