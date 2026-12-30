import Charts
import KulvarModel
import KulvarStats
import SwiftUI

// Cards that are not on the overview until they are added.

/// Today's form with the last three months behind it.
struct FormCard: View {
    var activities: [Activity]
    @Environment(AppModel.self) private var model
    @State private var days: [Fitness.Day] = []

    var body: some View {
        Button { model.requestedScreen = .form } label: {
            Card("Form") {
                if let today = days.last {
                    Headline(figure: Format.signed(today.form), sentence: Fitness.state(today).sentence, size: 34)
                    Chart(days) { day in
                        LineMark(x: .value("Day", day.date), y: .value("Load", day.fatigue), series: .value("Series", "fatigue"))
                            .foregroundStyle(Theme.heart)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                        LineMark(x: .value("Day", day.date), y: .value("Load", day.fitness), series: .value("Series", "fitness"))
                            .foregroundStyle(Theme.speed)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .frame(minHeight: 120, maxHeight: .infinity)
                    .accessibilityHidden(true)
                    HStack(spacing: 16) {
                        tile("Fitness", today.fitness, Theme.speed)
                        tile("Fatigue", today.fatigue, Theme.heart)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("form-card")
        .task(id: activities) {
            days = await Task.detached {
                Fitness.days(activities, load: TrainingLoad(activities), now: Calendar.trainingNow()).suffix(91)
            }.value
        }
    }

    private func tile(_ title: LocalizedStringResource, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            StatTile(title: title, value: Format.whole(value))
            Capsule().fill(color).frame(width: 16, height: 3)
        }
    }
}

/// The records set last, over all sports.
struct NewestRecordsCard: View {
    var activities: [Activity]
    @Environment(AppModel.self) private var model
    @State private var records: [Records.Record]?

    var body: some View {
        Card("Newest records") {
            if let records {
                if records.isEmpty { Text("No records yet").foregroundStyle(Theme.secondary) }
                VStack(spacing: 0) {
                    ForEach(records) { record in
                        NavigationLink(value: record.best.activity) { row(record) }.buttonStyle(.plain)
                        if record.id != records.last?.id { Divider().overlay(Theme.line) }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .accessibilityRegion("newest-records")
        .task(id: activities) {
            let newestFirst = await model.records().sorted { $0.best.activity.localStart > $1.best.activity.localStart }
            records = Array(newestFirst.prefix(5))
        }
    }

    private func row(_ record: Records.Record) -> some View {
        HStack(spacing: 14) {
            Image(systemName: record.kind.sport.symbol)
                .foregroundStyle(Theme.color(record.kind.sport))
                .frame(width: 30, height: 30)
                .background(Theme.color(record.kind.sport).opacity(0.14), in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(record.kind.title).fontWeight(.medium)
                Text(Format.day(record.best.activity.localStart)).font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            Text(record.kind.format(record.best.value)).font(.figure(18))
        }
        .lineLimit(1)
        .monospacedDigit()
        .padding(.vertical, 11)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
