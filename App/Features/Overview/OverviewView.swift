import KulvarModel
import KulvarStats
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @State private var isEditing = false

    var body: some View {
        let now = Calendar.trainingNow()
        Page(title: "Overview") {
            if model.activities.isEmpty {
                NoActivitiesView()
            } else if model.overview.cards.isEmpty {
                ContentUnavailableView {
                    Label("Nothing on the overview", systemImage: "rectangle.grid.1x2")
                } actions: {
                    Button("Customize overview") { isEditing = true }
                }
                .frame(maxWidth: .infinity, minHeight: 320)
            } else {
                ForEach(model.overview.rows, id: \.self) { row in
                    if row.count == 2 {
                        // On a phone they stack in the order they were given.
                        Columns(isReversed: row[0].isNarrow) {
                            card(.week, now: now)
                        } side: {
                            card(row[0].isNarrow ? row[0] : row[1], now: now)
                        }
                    } else {
                        card(row[0], now: now)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Customize overview", systemImage: "slider.horizontal.3") { isEditing = true }
                    .help("Choose what the overview shows")
                    .accessibilityIdentifier("customize")
            }
        }
        .sheet(isPresented: $isEditing) { OverviewEditor(layout: model.overview) }
        .accessibilityIdentifier("screen-overview")
    }

    @ViewBuilder private func card(_ card: OverviewCard, now: Date) -> some View {
        let activities = model.activities
        switch card {
        case .week: WeekCard(activities: activities, now: now)
        case .year: YearCard(activities: activities, now: now)
        case .races: RacesCard(activities: activities, now: now)
        case .goals: GoalsCard(activities: activities, now: now)
        case .recentWeeks: RecentWeeksCard(activities: activities, now: now)
        case .calendar: CalendarCard(activities: activities, now: now)
        case .latest: LatestCard(activities: Array(activities.prefix(5)))
        case .form: FormCard(activities: activities)
        case .volume:
            VolumeChartCard(
                volume: TrainingStats.volume(activities, by: .week, last: 26, now: now), metric: .duration, now: now)
        case .records: NewestRecordsCard(activities: activities)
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
    @Environment(AppModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label(model.isSyncing ? "Reading your activities" : "No activities yet", systemImage: "figure.run")
        } description: {
            Text(model.isSyncing ? "They appear here page by page." : "Sync to fetch your history from Garmin.")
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
