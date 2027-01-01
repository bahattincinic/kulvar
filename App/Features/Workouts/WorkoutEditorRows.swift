import KulvarModel
import KulvarWorkouts
import SwiftUI

extension Exercise {
    /// Held for a time rather than repeated.
    var isHeld: Bool { [.plank, .sidePlank].contains(movement?.pattern) || movement?.pattern == .run || name.localizedStandardContains("stretch") }
}

struct PlannedExerciseFields: View {
    @Binding var planned: Workout.PlannedExercise

    var body: some View {
        let gear = ExerciseLibrary[planned.exercise]?.gear ?? .other
        Stepper(value: $planned.sets, in: 1...20) { line("Sets", planned.sets.formatted()) }
        switch planned.amount {
        case .repetitions(let count):
            Stepper(
                value: Binding {
                    count
                } set: {
                    planned.amount = .repetitions($0)
                }, in: 1...100
            ) { line("Repetitions", count.formatted()) }
        case .seconds(let seconds):
            Stepper(
                value: Binding {
                    seconds
                } set: {
                    planned.amount = .seconds($0)
                }, in: 5...3600, step: 5
            ) {
                line("Time", Workout.Length.time(seconds))
            }
        }
        if gear.hasWeight || planned.weight != nil {
            Stepper(
                value: Binding {
                    planned.weight ?? 0
                } set: {
                    planned.weight = $0 > 0 ? $0 : nil
                }, in: 0...500, step: gear.weightStep
            ) {
                line("Weight", planned.weight.map(Format.weight) ?? "–")
            }
        }
        Stepper(value: $planned.rest, in: 0...600, step: 15) { line("Rest", planned.rest > 0 ? Workout.Length.time(planned.rest) : "–") }
        Toggle(
            "By time",
            isOn: Binding {
                if case .seconds = planned.amount { true } else { false }
            } set: {
                planned.amount = $0 ? .seconds(30) : .repetitions(10)
            })
    }

    private func line(_ title: LocalizedStringResource, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
    }
}

struct StepLine: View {
    var step: Workout.Step
    var sport: Sport
    var athlete: Athlete

    var body: some View {
        HStack(spacing: 12) {
            Capsule().fill(step.kind.color).frame(width: 4, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(step.length.text(sport)) \(Text(step.kind.title).foregroundStyle(Theme.secondary))").fontWeight(.medium)
                let details = [step.drill.flatMap { DrillLibrary[$0]?.name.local }, step.target.text(sport, athlete: athlete), step.note.isEmpty ? nil : step.note]
                    .compactMap { $0 }
                if !details.isEmpty { Text(details.joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(1) }
            }
        }
    }
}
