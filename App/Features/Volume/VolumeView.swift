import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// How much training there was per week, month or year.
struct VolumeView: View {
    @Environment(TrainingStore.self) private var training
    @State private var granularity = Granularity.week
    @State private var metric = Metric.duration
    @State private var sport: Sport?

    var body: some View {
        let now = Calendar.trainingNow()
        let sports = Sport.present(in: training.activities)
        let filtered = sport.map { sport in training.activities.filter { $0.sport == sport } } ?? training.activities
        let volume = TrainingStats.volume(filtered, by: granularity, last: periodCount, now: now)

        Page(title: "Volume") {
            if training.activities.isEmpty {
                NoActivitiesView()
            } else {
                SportFilter(selection: $sport, sports: sports) { GranularityPill(selection: $granularity) }
                if volume.buckets.isEmpty, let latest = filtered.first {
                    nothingLately(latest)
                } else {
                    VolumeChartCard(volume: volume, metric: $metric, now: now)
                    VolumeTable(volume: volume, sport: sport, now: now)
                }
            }
        }
        .accessibilityIdentifier("screen-volume")
    }

    /// Rows of zeros would look like a mistake.
    private func nothingLately(_ latest: Activity) -> some View {
        ContentUnavailableView {
            Label("Nothing in this time", systemImage: latest.sport.symbol)
        } description: {
            Text("The latest was \(latest.name) on \(Format.day(latest.localStart)).")
        } actions: {
            NavigationLink(value: latest) { Text("Open it").foregroundStyle(.white) }.buttonStyle(.borderedProminent)
            if granularity != .year { Button("Show all years") { granularity = .year } }
        }
        .frame(maxWidth: .infinity, minHeight: 320)
        .accessibilityRegion("volume-empty")
    }

    private var periodCount: Int {
        switch granularity {
        case .week: 26
        case .month: 24
        case .year:
            // As far back as the data goes, two at least so there is something to compare.
            max(2, (training.activities.last.map { yearsBack(to: $0.localStart) } ?? 1) + 1)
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

struct GranularityPill: View {
    @Binding var selection: Granularity

    var body: some View {
        MenuPill(label: "Period", selection: $selection, options: Granularity.allCases, identifier: "granularity") {
            String(localized: $0.title)
        }
    }
}

/// Choices side by side, stacked when there is no room.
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
    }
}
