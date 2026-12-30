import KulvarModel
import SwiftUI

/// What the training is for: goals to keep up with and races to get to.
struct PlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        let now = Calendar.trainingNow()
        Page(title: "Plan") {
            if model.activities.isEmpty {
                NoActivitiesView()
            } else if isWide {
                Pair(ratio: 1) {
                    GoalsCard(activities: model.activities, now: now)
                    RacesCard(activities: model.activities, now: now)
                }
                .environment(\.fillsRow, true)
            } else {
                GoalsCard(activities: model.activities, now: now)
                RacesCard(activities: model.activities, now: now)
            }
        }
        .accessibilityIdentifier("screen-plan")
    }
}
