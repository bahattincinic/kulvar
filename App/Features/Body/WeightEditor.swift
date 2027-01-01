import KulvarModel
import KulvarStats
import SwiftUI

/// A weight while it is being typed in.
struct WeightEntry: Identifiable {
    let id = UUID()
    /// The day it was entered for before, when it is a correction.
    var former: Date?
    var day: Date
    var kilograms: Double?

    /// Today's. The last weight is not filled in, because it would be saved again by mistake.
    static func new(trend: WeightTrend, now: Date) -> WeightEntry { WeightEntry(day: Calendar.training.startOfDay(for: now)) }
}

struct WeightEditor: View {
    @State var entry: WeightEntry
    @Environment(BodyCoordinator.self) private var measures
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTyping: Bool

    private var isPlausible: Bool { entry.kilograms.map(BodyWeight.plausible.contains) ?? false }

    var body: some View {
        NavigationStack {
            Form {
                KilogramField(title: .bodyWeight, value: $entry.kilograms, identifier: "weight-value").focused($isTyping)
                DatePicker("Date", selection: $entry.day, in: ...Calendar.trainingNow(), displayedComponents: .date)
                    .environment(\.timeZone, .gmt)
                if let former = entry.former {
                    Button("Delete weight", role: .destructive) {
                        measures.removeWeight(former)
                        dismiss()
                    }
                    .accessibilityIdentifier("delete-weight")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(entry.former == nil ? "Add weight" : "Edit weight")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!isPlausible).accessibilityIdentifier("save-weight")
                }
            }
        }
        .onAppear { isTyping = entry.former == nil }
        #if os(macOS)
            .frame(width: 400, height: 260)
        #else
            .presentationDetents([.medium, .large])
        #endif
    }

    private func save() {
        guard let kilograms = entry.kilograms else { return }
        measures.saveWeight(
            BodyWeight(day: Calendar.training.startOfDay(for: entry.day), kilograms: kilograms), replacing: entry.former)
        dismiss()
    }
}

struct WeightGoalEditor: View {
    private let former: WeightGoal?
    @State private var start: Double?
    @State private var target: Double?
    @State private var hasDate: Bool
    @State private var date: Date
    @Environment(PersonalDataStore.self) private var personal
    @Environment(BodyCoordinator.self) private var measures
    @Environment(\.dismiss) private var dismiss

    /// - Parameter current: What the person weighs now, if it is known.
    init(goal: WeightGoal?, current: Double?) {
        former = goal
        _start = State(initialValue: goal?.start ?? current.map { ($0 * 10).rounded() / 10 })
        _target = State(initialValue: goal?.target)
        _hasDate = State(initialValue: goal?.by != nil)
        let today = Calendar.training.startOfDay(for: Calendar.trainingNow())
        _date = State(initialValue: goal?.by ?? today.addingTimeInterval(84 * 86_400))
    }

    private var goal: WeightGoal? {
        guard let start, let target, start != target, BodyWeight.plausible.contains(start), BodyWeight.plausible.contains(target) else { return nil }
        let today = Calendar.training.startOfDay(for: Calendar.trainingNow())
        // Another starting weight is another start.
        let startDay = former.flatMap { $0.start == start ? $0.startDay : nil } ?? today
        return WeightGoal(start: start, startDay: startDay, target: target, by: hasDate ? Calendar.training.startOfDay(for: date) : nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    KilogramField(title: "Weight at the start", value: $start, identifier: "goal-start")
                    KilogramField(title: "Goal", value: $target, identifier: "goal-target")
                    Toggle("Until a date", isOn: $hasDate).accessibilityIdentifier("goal-has-date")
                    if hasDate {
                        DatePicker("Date", selection: $date, in: Calendar.trainingNow().addingTimeInterval(7 * 86_400)..., displayedComponents: .date)
                            .environment(\.timeZone, .gmt)
                    }
                } footer: {
                    if let goal, let pace = goal.pace {
                        Text(
                            goal.isFast
                                ? "That is \(Format.weightChange(pace)) a week, more than 1% of your weight. A slower pace is easier to keep, and leaves you the strength to train."
                                : "That is \(Format.weightChange(pace)) a week."
                        )
                        .settingsNote()
                        .accessibilityIdentifier("goal-pace")
                    }
                }
                if former != nil {
                    Button("Delete goal", role: .destructive) {
                        personal.body.setGoal(nil)
                        dismiss()
                    }
                    .accessibilityIdentifier("delete-weight-goal")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Weight goal")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let goal { measures.saveWeightGoal(goal) }
                        dismiss()
                    }
                    .disabled(goal == nil)
                    .accessibilityIdentifier("save-weight-goal")
                }
            }
        }
        #if os(macOS)
            .frame(width: 420, height: 360)
        #else
            .presentationDetents([.medium, .large])
        #endif
    }
}

private struct KilogramField: View {
    var title: LocalizedStringResource
    @Binding var value: Double?
    var identifier: String

    var body: some View {
        LabeledContent {
            HStack {
                TextField(value: $value, format: .number.precision(.fractionLength(0...2))) { Text(title) }
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                        .keyboardType(.decimalPad)
                    #endif
                    .accessibilityIdentifier(identifier)
                Text(verbatim: "kg").foregroundStyle(Theme.secondary)
            }
        } label: {
            Text(title)
        }
    }
}
