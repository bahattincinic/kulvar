import KulvarModel
import KulvarStats
import SwiftUI

/// The best in each distance, duration and power: ever, or in one year next to another.
struct RecordsView: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(TrainingStore.self) private var training
    @State private var sport: Sport?
    @State private var records: [Records.Record]?
    /// Nil shows the best ever.
    @State private var year: Int?
    @State private var other: Int?

    var body: some View {
        Page(title: "Records") {
            if training.activities.isEmpty {
                NoActivitiesView()
            } else if let records {
                let shown = records.filter { record in
                    guard let year else { return true }
                    return record.byYear[year] != nil || other.map { record.byYear[$0] != nil } ?? false
                }
                let sports = Sport.allCases.filter { sport in shown.contains { $0.kind.sport == sport } }
                let chosen = sport.flatMap { sports.contains($0) ? $0 : nil }
                yearRow(Set(records.flatMap(\.byYear.keys)).sorted(by: >))
                SportFilter(selection: $sport, sports: sports)
                if let year, let other {
                    YearSummary(year: year, other: other, records: shown.filter { chosen == nil || $0.kind.sport == chosen })
                }
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 320), spacing: Theme.spacing, alignment: .top)], spacing: Theme.spacing
                ) {
                    ForEach(sports.filter { chosen == nil || chosen == $0 }) { sport in
                        RecordsCard(sport: sport, records: shown.filter { $0.kind.sport == sport }, year: year, other: other)
                    }
                }
                Text(explanation)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 320)
            }
        }
        .task(id: training.activities) {
            let records = await training.records()
            if !Task.isCancelled { self.records = records }
        }
        .accessibilityIdentifier("screen-records")
    }

    private func yearRow(_ years: [Int]) -> some View {
        let selection = Binding {
            year
        } set: { new in
            year = new
            // The year before is what people want to know about first.
            other = new.flatMap { new in years.first { $0 < new } ?? years.first { $0 != new } }
        }
        return HStack(spacing: 10) {
            MenuPill(label: "Year", selection: selection, options: [nil] + years.map(Optional.some), identifier: "records-year") {
                $0.map(String.init) ?? String(localized: "All time")
            }
            if let year {
                Text("vs").font(.subheadline).foregroundStyle(Theme.secondary)
                MenuPill(
                    label: "Compare with", selection: $other, options: [nil] + years.filter { $0 != year }.map(Optional.some),
                    identifier: "records-other"
                ) { $0.map(String.init) ?? String(localized: "Nothing") }
            }
            Spacer(minLength: 0)
        }
    }

    private var explanation: LocalizedStringResource {
        switch sessions.source {
        case .garmin: "Times and power come from what Garmin worked out for each activity. Older activities may have none."
        case .health: "Times and power are worked out from the distance and power Apple Health has for each workout."
        case .polar: "Times and power are worked out from the distance and power Polar has for each session."
        }
    }
}

/// How one year did against another, in a sentence.
private struct YearSummary: View {
    var year: Int
    var other: Int
    var records: [Records.Record]

    var body: some View {
        let changes = records.compactMap { $0.change(in: year, since: other) }
        let better = changes.count { $0.isBetter && $0.difference > 0 }
        Card {
            if changes.isEmpty {
                Text("There is nothing yet that both \(String(year)) and \(String(other)) have.").foregroundStyle(Theme.secondary)
            } else {
                Headline(
                    figure: "\(better) / \(changes.count)",
                    sentence: String(localized: "records are better in \(String(year)) than in \(String(other))"), size: 34)
            }
        }
        .accessibilityRegion("records-summary")
    }
}

private struct RecordsCard: View {
    var sport: Sport
    var records: [Records.Record]
    var year: Int?
    var other: Int?
    private let thisYear = Calendar.training.component(.year, from: Calendar.trainingNow())

    var body: some View {
        Card {
            CardHeader(sport.title, symbol: sport.symbol, color: Theme.color(sport))
            VStack(spacing: 0) {
                ForEach(records) { record in
                    if let best = shown(record) {
                        NavigationLink(value: best.activity) { row(record, best) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("record")
                    } else {
                        row(record, nil)
                    }
                    if record.id != records.last?.id { Divider().overlay(Theme.line) }
                }
            }
        }
        .accessibilityRegion("records-\(sport.rawValue)")
    }

    private func shown(_ record: Records.Record) -> Records.Best? { year.map { record.byYear[$0] } ?? record.best }

    private func row(_ record: Records.Record, _ best: Records.Best?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.kind.title)
                Text(best.map { Format.day($0.activity.localStart) } ?? String(localized: "Not this year"))
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                FigureText(best.map { record.kind.format($0.value) } ?? "–", size: 18)
                note(record, best).font(.caption)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .monospacedDigit()
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func note(_ record: Records.Record, _ best: Records.Best?) -> some View {
        if let year {
            HStack(spacing: 6) {
                if let other, let change = record.change(in: year, since: other) {
                    Text(record.kind.describe(change)).foregroundStyle(change.isBetter ? Theme.good : Theme.secondary)
                } else if let other, let before = record.byYear[other] {
                    Text(verbatim: "\(other): \(record.kind.format(before.value))").foregroundStyle(Theme.secondary)
                }
                if best != nil, best?.activity.id == record.best.activity.id {
                    Label("Best ever", systemImage: "trophy.fill").labelStyle(TightLabelStyle()).foregroundStyle(Theme.accent)
                }
            }
        } else if record.byYear[thisYear]?.activity.id == record.best.activity.id {
            Text("Set this year").foregroundStyle(Theme.accent)
        } else {
            Text(years(record)).foregroundStyle(Theme.secondary)
        }
    }

    /// The best of this year and last year: "2026 45:30 · 2025 46:10".
    private func years(_ record: Records.Record) -> String {
        [thisYear, thisYear - 1].compactMap { year in
            record.byYear[year].map { "\(year) \(record.kind.format($0.value))" }
        }.joined(separator: " · ")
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

    /// "1:25 faster", or "12 W less".
    func describe(_ change: Records.Record.Change) -> String {
        let size = format(change.difference)
        // Half a second or half a watt apart reads as nothing.
        if size == format(0) { return String(localized: "The same") }
        if isLowerBetter {
            return change.isBetter ? String(localized: "\(size) faster") : String(localized: "\(size) slower")
        }
        return change.isBetter ? String(localized: "\(size) more") : String(localized: "\(size) less")
    }
}
