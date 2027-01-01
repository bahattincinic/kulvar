import KulvarModel
import KulvarStats
import SwiftUI

/// Every goal as a lane: how far it is, with a mark where an even pace would be.
struct GoalsCard: View {
    var activities: [Activity]
    var now: Date
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Goal?

    var body: some View {
        Card {
            CardHeader("Goals", symbol: "target") {
                Button("Add goal", systemImage: "plus") {
                    edited = Goal(granularity: .year, metric: .distance, target: 0)
                }
                .accessibilityIdentifier("add-goal")
            }
            if personal.goals.all.isEmpty {
                Text("Set an amount for the week, month or year, and see whether you are on pace.")
                    .foregroundStyle(Theme.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 28)], alignment: .leading, spacing: 22) {
                ForEach(personal.goals.all) { goal in
                    Button {
                        edited = goal
                    } label: {
                        GoalLane(goal: goal, progress: GoalProgress(goal, activities: activities, now: now))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("goal")
                }
            }
        }
        .sheet(item: $edited) { GoalEditor(goal: $0) }
        .accessibilityRegion("goals-card")
    }
}

struct GoalLane: View {
    var goal: Goal
    var progress: GoalProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(goal.title(in: progress.period)).font(.subheadline).foregroundStyle(Theme.secondary)
                Spacer()
                Text(Format.portion(progress.share)).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                FigureText(goal.metric.format(progress.done), size: 26)
                Text("of \(goal.metric.format(goal.target))").foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            GoalBar(goal: goal, progress: progress)
            Text(goal.sentence(progress)).font(.subheadline)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// How full a goal is, with a mark where an even pace would be.
struct GoalBar: View {
    var goal: Goal
    var progress: GoalProgress

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.groove).frame(height: 7)
                Capsule().fill(goal.color).frame(width: max(min(progress.share, 1) * width, 7), height: 7)
                if !progress.isReached {
                    Capsule()
                        .fill(Theme.text)
                        .frame(width: 3, height: 15)
                        .offset(x: min(progress.expected / max(goal.target, 1), 1) * width - 1.5)
                }
            }
            .frame(height: 20)
        }
        .frame(height: 20)
    }
}

struct GoalEditor: View {
    @State var goal: Goal
    @State private var amount: Double?
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTyping: Bool

    init(goal: Goal) {
        _goal = State(initialValue: goal)
        _amount = State(initialValue: goal.target > 0 ? goal.target / goal.metric.axisDivisor : nil)
    }

    private var isNew: Bool { !personal.goals.all.contains { $0.id == goal.id } }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Every", selection: $goal.granularity) {
                    ForEach(Granularity.allCases) { Text($0.title).tag($0) }
                }
                Picker("Sport", selection: $goal.sport) {
                    Text("All sports").tag(Sport?.none)
                    ForEach(Sport.present(in: training.activities)) { Text($0.title).tag(Sport?.some($0)) }
                }
                Picker("Measure", selection: $goal.metric) {
                    ForEach(Metric.allCases) { Text($0.title).tag($0) }
                }
                LabeledContent("Goal") {
                    HStack {
                        TextField("Goal", value: $amount, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .focused($isTyping)
                            #if os(iOS)
                                .keyboardType(.decimalPad)
                            #endif
                            .accessibilityIdentifier("goal-amount")
                        Text(goal.metric.axisUnit).foregroundStyle(Theme.secondary)
                    }
                }
                if !isNew {
                    Button("Delete goal", role: .destructive) {
                        personal.goals.remove(goal)
                        dismiss()
                    }
                    .accessibilityIdentifier("delete-goal")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New goal" : "Edit goal")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        goal.target = (amount ?? 0) * goal.metric.axisDivisor
                        personal.goals.save(goal)
                        dismiss()
                    }
                    .disabled((amount ?? 0) <= 0)
                    .accessibilityIdentifier("save-goal")
                }
            }
        }
        .onAppear { isTyping = isNew }
        #if os(macOS)
            .frame(width: 420, height: 340)
        #else
            .presentationDetents([.medium, .large])
        #endif
    }
}
