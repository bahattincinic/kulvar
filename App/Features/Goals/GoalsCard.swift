import KulvarModel
import KulvarStats
import SwiftUI

/// Every goal as a lane: how far it is, with a mark where an even pace would be.
struct GoalsCard: View {
    var activities: [Activity]
    var now: Date
    @Environment(AppModel.self) private var model
    @State private var edited: Goal?

    var body: some View {
        Card {
            HStack {
                Text("Goals").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Add goal", systemImage: "plus") {
                    edited = Goal(granularity: .year, metric: .distance, target: 0)
                }
                .accessibilityIdentifier("add-goal")
            }
            if model.goals.all.isEmpty {
                Text("Set an amount for the week, month or year, and see whether you are on pace.")
                    .foregroundStyle(Theme.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 28)], alignment: .leading, spacing: 22) {
                ForEach(model.goals.all) { goal in
                    Button { edited = goal } label: {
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

private struct GoalLane: View {
    var goal: Goal
    var progress: GoalProgress

    var body: some View {
        let color = goal.sport.map(Theme.color) ?? Theme.accent
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline).foregroundStyle(Theme.secondary)
                Spacer()
                Text(Format.portion(progress.share)).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(goal.metric.format(progress.done)).font(.figure(24))
                Text("of \(goal.metric.format(goal.target))").foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.raised).frame(height: 12)
                    Capsule().fill(color).frame(width: max(min(progress.share, 1) * width, 12), height: 12)
                    if !progress.isReached {
                        Capsule()
                            .fill(Theme.text)
                            .frame(width: 3, height: 20)
                            .offset(x: min(progress.expected / max(goal.target, 1), 1) * width - 1.5)
                    }
                }
                .frame(height: 20)
            }
            .frame(height: 20)
            Text(sentence).font(.subheadline)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        [String(localized: goal.sport?.title ?? "All sports"), progress.period.title].joined(separator: " · ")
    }

    private var sentence: String {
        if progress.isReached { return String(localized: "Reached") }
        let amount = goal.metric.format(abs(progress.lead))
        if amount == goal.metric.format(0) { return String(localized: "Right on pace") }
        return progress.lead > 0
            ? String(localized: "\(amount) ahead of an even pace")
            : String(localized: "\(amount) behind an even pace")
    }
}

private struct GoalEditor: View {
    @State var goal: Goal
    @State private var amount: Double?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTyping: Bool

    init(goal: Goal) {
        _goal = State(initialValue: goal)
        _amount = State(initialValue: goal.target > 0 ? goal.target / goal.metric.axisDivisor : nil)
    }

    private var isNew: Bool { !model.goals.all.contains { $0.id == goal.id } }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Every", selection: $goal.granularity) {
                    ForEach(Granularity.allCases) { Text($0.title).tag($0) }
                }
                Picker("Sport", selection: $goal.sport) {
                    Text("All sports").tag(Sport?.none)
                    ForEach(Sport.present(in: model.activities)) { Text($0.title).tag(Sport?.some($0)) }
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
                        model.goals.remove(goal)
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
                        model.goals.save(goal)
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
