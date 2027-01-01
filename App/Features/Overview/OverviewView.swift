import KulvarModel
import KulvarStats
import SwiftUI

struct OverviewView: View {
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var comparedMetric = Metric.duration
    @Environment(\.isWideLayout) private var isWide
    @State private var week = Period(.week, containing: Calendar.trainingNow())

    var body: some View {
        let now = Calendar.trainingNow()
        let summary = WeekSummary(activities: training.activities, week: week, now: now)
        Page(title: title(now: now)) {
            if training.activities.isEmpty {
                NoActivitiesView()
            } else {
                ForEach(personal.overview.rows(paired: isWide), id: \.self) { row in
                    if row.count == 2 {
                        Pair(ratio: row[0].width == .narrow ? 1 / 1.44 : 1.44) {
                            ForEach(row) { card($0, summary, now: now) }
                        }
                        .environment(\.fillsRow, true)
                    } else {
                        card(row[0], summary, now: now)
                    }
                }
                if !isWide || personal.overview.cards.isEmpty {
                    customize.frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
        } controls: {
            if !training.activities.isEmpty {
                if isWide { customize.labelStyle(.iconOnly).foregroundStyle(Theme.secondary) }
                WeekPicker(week: $week, first: training.activities.last?.localStart ?? now, now: now)
            }
        }
        .accessibilityIdentifier("screen-overview")
    }

    private var customize: some View {
        CustomizeButton(title: "Customize overview", layout: personal.overview, identifier: "overview")
    }

    private func title(now: Date) -> LocalizedStringResource {
        let current = Period(.week, containing: now)
        if week == current { return "This week" }
        if week == current.shifted(by: -1) { return "Last week" }
        return "Week \(Calendar.training.component(.weekOfYear, from: week.start))"
    }

    @ViewBuilder private func card(_ card: OverviewCard, _ summary: WeekSummary, now: Date) -> some View {
        let activities = training.activities
        switch card {
        case .week: WeekCard(summary: summary)
        case .sports: SportsCard(summary: summary)
        case .daily: DailyCard(activities: activities, week: week, now: now)
        case .year: YearCard(activities: activities, now: now)
        case .races: RacesCard(activities: activities, now: now)
        case .goals: GoalsCard(activities: activities, now: now)
        case .recentWeeks: RecentWeeksCard(activities: activities, now: now)
        case .calendar: CalendarCard(activities: activities, now: now)
        case .latest: LatestCard(activities: Array(activities.prefix(5)))
        case .form: FormCard(activities: activities)
        case .volume:
            VolumeChartCard(
                volume: TrainingStats.volume(activities, by: .week, last: 26, now: now), metric: $comparedMetric, now: now)
        case .records: NewestRecordsCard(activities: activities)
        case .progress: ProgressCard(activities: activities, week: week, now: now)
        case .recovery: RecoveryCard()
        case .weight: WeightCard(now: now)
        case .intensity: IntensityCard(activities: activities, now: now)
        case .play: PlayCard()
        case .rhythm: RhythmCard(activities: activities, now: now)
        }
    }
}

private struct LatestCard: View {
    var activities: [Activity]

    var body: some View {
        Card("Latest") {
            VStack(spacing: 0) {
                ForEach(activities) { activity in
                    NavigationLink(value: activity) { ActivityRow(activity: activity) }.buttonStyle(.plain)
                    if activity.id != activities.last?.id { Divider().overlay(Theme.line) }
                }
            }
        }
    }
}

struct NoActivitiesView: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(SyncCoordinator.self) private var sync

    var body: some View {
        ContentUnavailableView {
            Label(sync.isRunning ? "Reading your activities" : "No activities yet", systemImage: "figure.run")
        } description: {
            if sync.isRunning {
                Text("They appear here page by page.")
            } else if sessions.source == .health {
                // iOS never tells an app that it was refused.
                Text("If there are workouts in Apple Health, open the Health app, tap your picture, then Apps, Kulvar, and turn everything on.")
            } else if sessions.source == .polar {
                Text("Sync to fetch your history from Polar Flow.")
            } else {
                Text("Sync to fetch your history from Garmin.")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 320)
    }
}

/// The training calendar's two newest rows: what was done this week, over what was done last week.
private struct RecentWeeksCard: View {
    var activities: [Activity]
    var now: Date

    var body: some View {
        let weeks = CalendarWeek.weeks(activities, last: 2, now: now)
        let titles: [LocalizedStringResource] = ["This week", "Last week"]
        Card {
            VStack(spacing: 20) {
                ForEach(weeks.indices, id: \.self) { index in
                    CalendarWeekRow(
                        week: weeks[index], today: Calendar.training.startOfDay(for: now), title: titles[index])
                }
            }
        }
        .accessibilityRegion("recent-weeks")
    }
}
