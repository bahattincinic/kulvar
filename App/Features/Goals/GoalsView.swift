import KulvarModel
import KulvarStats
import SwiftUI

/// All goals by how often they start over, each with where it is heading and how it went before.
struct GoalsView: View {
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Goal?
    @State private var setsWeightGoal = false

    var body: some View {
        let now = Calendar.trainingNow()
        Page(title: "Goals") {
            if personal.goals.all.isEmpty {
                ContentUnavailableView {
                    Label("No goals yet", systemImage: "target")
                } description: {
                    Text("Set an amount for the week, month or year, and see whether you are on pace.")
                }
                .frame(minHeight: 320)
            }
            ForEach(Granularity.allCases) { granularity in
                let goals = personal.goals.all.filter { $0.granularity == granularity }
                if !goals.isEmpty {
                    Card(granularity.every, symbol: "target") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 28)], alignment: .leading, spacing: 26) {
                            ForEach(goals) { goal in
                                Button {
                                    edited = goal
                                } label: {
                                    GoalStory(goal: goal, activities: training.activities, now: now)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("goal")
                            }
                        }
                    }
                }
            }
            if personal.body.showsWeight {
                Card(.bodyWeight, symbol: "scalemass.fill") { WeightLane(now: now) }.accessibilityRegion("weight-card")
            } else {
                Button {
                    setsWeightGoal = true
                } label: {
                    Label("Set a weight goal", systemImage: "scalemass").frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("set-weight-goal")
            }
        } controls: {
            #if os(iOS)
                if !personal.goals.all.isEmpty {
                    PictureButton(title: "Share a picture of the goals", identifier: "share-goals") { GoalPictureSheet() }
                }
            #endif
            AddButton(title: "Add goal", identifier: "add-goal") {
                edited = Goal(granularity: .year, metric: .distance, target: 0)
            }
        }
        .sheet(item: $edited) { GoalEditor(goal: $0) }
        .sheet(isPresented: $setsWeightGoal) { WeightGoalEditor(goal: nil, current: nil) }
        .modifier(InlineTitle())
        .accessibilityIdentifier("screen-goals")
    }
}

private struct GoalStory: View {
    var goal: Goal
    var activities: [Activity]
    var now: Date

    var body: some View {
        let progress = GoalProgress(goal, activities: activities, now: now)
        let history = goal.history(activities, last: goal.granularity == .week ? 8 : goal.granularity == .month ? 6 : 3, now: now)
        VStack(alignment: .leading, spacing: 10) {
            GoalLane(goal: goal, progress: progress)
            if !progress.isReached, let projected = progress.projected {
                Label("On course for \(goal.metric.format(projected))", systemImage: "arrow.up.right")
                    .labelStyle(TightLabelStyle()).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            if !history.isEmpty {
                HStack(spacing: 6) {
                    ForEach(history, id: \.period.id) { past in
                        Image(systemName: past.isReached ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(past.isReached ? goal.color : Theme.secondary.opacity(0.5))
                            .accessibilityHidden(true)
                    }
                    Text("Reached \(history.count(where: \.isReached)) of \(history.count) before").foregroundStyle(Theme.secondary)
                }
                .font(.caption)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension Granularity {
    fileprivate var every: LocalizedStringResource {
        switch self {
        case .week: "Every week"
        case .month: "Every month"
        case .year: "Every year"
        }
    }
}
