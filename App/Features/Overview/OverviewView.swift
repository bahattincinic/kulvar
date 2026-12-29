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
                WeekCard(activities: model.activities, now: now)
                CalendarCard(activities: model.activities, now: now)
                Card("Latest") {
                    VStack(spacing: 0) {
                        ForEach(model.activities.prefix(5)) { activity in
                            NavigationLink(value: activity) { ActivityRow(activity: activity) }
                                .buttonStyle(.plain)
                            if activity.id != model.activities.prefix(5).last?.id { Divider().overlay(Theme.line) }
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("screen-overview")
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
