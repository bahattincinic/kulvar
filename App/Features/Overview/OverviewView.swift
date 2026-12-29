import KulvarModel
import KulvarStats
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let now = Calendar.trainingNow()
        Page(title: "Overview") {
            if model.activities.isEmpty {
                NoActivitiesView()
            } else {
                Columns {
                    WeekCard(activities: model.activities, now: now)
                } side: {
                    YearCard(activities: model.activities, now: now)
                }
                RacesCard(activities: model.activities, now: now)
                GoalsCard(activities: model.activities, now: now)
                RecentWeeksCard(activities: model.activities, now: now)
                CalendarCard(activities: model.activities, now: now)
                LatestCard(activities: Array(model.activities.prefix(5)))
            }
        }
        .accessibilityIdentifier("screen-overview")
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
