import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// Any two weeks, months or years against each other.
struct CompareView: View {
    @Environment(TrainingStore.self) private var training
    @State private var granularity = Granularity.year
    @State private var metric = Metric.distance
    @State private var sport: Sport?
    @State private var current = Period(.year, containing: Calendar.trainingNow())
    @State private var previous = Period(.year, containing: Calendar.trainingNow()).shifted(by: -1)

    var body: some View {
        let now = Calendar.trainingNow()
        let filtered = sport.map { sport in training.activities.filter { $0.sport == sport } } ?? training.activities

        Page(title: "Compare") {
            if training.activities.isEmpty {
                NoActivitiesView()
            } else {
                SportFilter(selection: $sport, sports: Sport.present(in: training.activities)) {
                    GranularityPill(selection: $granularity)
                }
                HStack(spacing: 10) {
                    periodMenu("First period", selection: $current, identifier: "period-a")
                    Text("vs").font(.subheadline).foregroundStyle(Theme.secondary)
                    periodMenu("Second period", selection: $previous, identifier: "period-b")
                    Spacer(minLength: 0)
                }
                CumulativeCard(
                    activities: filtered, metric: $metric, current: current, previous: previous, now: now)
                ComparisonTable(
                    comparison: TrainingStats.compare(filtered, current, with: previous, now: now),
                    current: current, previous: previous, isPartial: current.contains(now) || previous.contains(now))
            }
        }
        .onChange(of: granularity) {
            current = Period(granularity, containing: Calendar.trainingNow())
            previous = current.shifted(by: -1)
        }
        .accessibilityIdentifier("screen-compare")
    }

    private func periodMenu(
        _ label: LocalizedStringResource, selection: Binding<Period>, identifier: String
    ) -> some View {
        MenuPill(label: label, selection: selection, options: periods, identifier: identifier) { $0.title }
    }

    /// Every period since the first activity, newest first.
    private var periods: [Period] {
        let first = training.activities.last?.localStart ?? .now
        var periods = [Period(granularity, containing: Calendar.trainingNow())]
        while let last = periods.last, last.start > first { periods.append(last.shifted(by: -1)) }
        if !periods.contains(previous) { periods.append(previous) }
        return periods
    }
}
