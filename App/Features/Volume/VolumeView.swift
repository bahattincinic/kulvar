import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// How much training there was per week, month or year.
struct VolumeView: View {
    @Environment(AppModel.self) private var model
    @State private var granularity = Granularity.week
    @State private var metric = Metric.duration
    @State private var sport: Sport?

    var body: some View {
        let now = Calendar.trainingNow()
        let sports = Sport.present(in: model.activities)
        let filtered = sport.map { sport in model.activities.filter { $0.sport == sport } } ?? model.activities
        let volume = TrainingStats.volume(filtered, by: granularity, last: periodCount, now: now)

        Page(title: "Volume") {
            if model.activities.isEmpty {
                NoActivitiesView()
            } else {
                ControlRow {
                    Picker("Period", selection: $granularity) {
                        ForEach(Granularity.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("granularity")
                    Picker("Measure", selection: $metric) {
                        ForEach(Metric.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("metric")
                }
                SportFilter(selection: $sport, sports: sports)
                VolumeChartCard(volume: volume, metric: metric, now: now)
                VolumeTable(volume: volume, now: now)
            }
        }
        .accessibilityIdentifier("screen-volume")
    }

    private var periodCount: Int {
        switch granularity {
        case .week: 26
        case .month: 24
        case .year:
            // As far back as the data goes, two at least so there is something to compare.
            max(2, (model.activities.last.map { yearsBack(to: $0.localStart) } ?? 1) + 1)
        }
    }

    private func yearsBack(to date: Date) -> Int {
        let calendar = Calendar.training
        return calendar.component(.year, from: Calendar.trainingNow()) - calendar.component(.year, from: date)
    }
}

extension Sport {
    static func present(in activities: [Activity]) -> [Sport] {
        let found = Set(activities.map(\.sport))
        return allCases.filter(found.contains)
    }
}

/// Segmented pickers side by side, stacked when there is no room.
struct ControlRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                content.fixedSize()
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 10) { content }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}
