import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

/// One workout: what it adds up to, what it is made of, and the way to do it.
struct WorkoutDetailView: View {
    var id: Workout.ID
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide
    @Environment(\.dismiss) private var dismiss
    @State private var edited: Workout?
    @State private var played: Workout?
    @State private var sent: Workout?
    @State private var editsNumbers = false
    @State private var asksToDelete = false

    var body: some View {
        let workout = personal.workouts[id]
        ScrollView {
            if let workout {
                VStack(alignment: .leading, spacing: Theme.spacing) {
                    heading(workout)
                    if personal.workouts.failedToSave {
                        Label("Your last change could not be saved. Is the disk full?", systemImage: "exclamationmark.triangle").foregroundStyle(Theme.heart)
                    }
                    if let route = workout.route { RouteSections(workout: workout, route: route) }
                    if !workout.blocks.isEmpty {
                        Card { WorkoutChart(workout: workout, athlete: personal.workouts.athlete).frame(height: isWide ? 170 : 120) }
                        ForEach(workout.blocks) { BlockCard(block: $0, sport: workout.sport, athlete: personal.workouts.athlete) }
                        numbers(workout)
                    }
                    if !workout.exercises.isEmpty { exercises(workout) }
                    if !workout.note.isEmpty {
                        Card("Note", symbol: "text.alignleft") { Text(workout.note).foregroundStyle(Theme.secondary).textSelection(.enabled) }
                    }
                }
                .padding(.horizontal, isWide ? 28 : Theme.spacing)
                .padding(.vertical, isWide ? 22 : 8)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.background)
        .navigationTitle(Text(verbatim: workout?.title ?? ""))
        .modifier(InlineTitle())
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Send", systemImage: "square.and.arrow.up") { sent = workout }.accessibilityIdentifier("send-workout")
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        if let workout { personal.workouts.save(workout.duplicate(title: String(localized: "\(workout.title) copy"))) }
                        dismiss()
                    }
                    .accessibilityIdentifier("duplicate-workout")
                    Button("Delete workout", systemImage: "trash", role: .destructive) { asksToDelete = true }
                        .accessibilityIdentifier("delete-workout")
                }
                .accessibilityIdentifier("workout-more")
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { edited = workout }.accessibilityIdentifier("edit-workout")
            }
        }
        .confirmationDialog("Delete this workout?", isPresented: $asksToDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) { personal.workouts.remove(id) }.accessibilityIdentifier("confirm-delete")
        }
        .modifier(EditorCover(workout: $edited))
        .sheet(item: $sent) { SendView(workout: $0) }
        .sheet(isPresented: $editsNumbers) { AthleteView() }
        .modifier(PlayerCover(workout: $played))
        .onChange(of: workout == nil, initial: true) { _, isGone in if isGone { dismiss() } }
        .accessibilityIdentifier("screen-workout")
    }

    private func heading(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Label {
                    Text(workout.sport.title)
                } icon: {
                    Image(systemName: workout.symbol).foregroundStyle(Theme.color(workout.sport))
                }
                .font(.subheadline.weight(.semibold))
                Text(workout.title).font(.system(isWide ? .largeTitle : .title, weight: .bold)).tracking(-0.8)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(workout.summary(for: personal.workouts.athlete)).foregroundStyle(Theme.secondary)
            }
            if workout.canPlay {
                Button {
                    played = workout
                } label: {
                    Label("Start", systemImage: "play.fill").font(.headline).frame(maxWidth: isWide ? 220 : .infinity, minHeight: 36).foregroundStyle(.white)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("play-workout")
            }
        }
    }

    /// The thresholds the steps are worked out from.
    private func numbers(_ workout: Workout) -> some View {
        let athlete = personal.workouts.athlete
        let text =
            switch workout.sport {
            case .ride: athlete.ftp.map { "FTP \(Format.whole($0)) W" } ?? String(localized: "Set your FTP")
            case .swim: String(localized: "Threshold \(Format.effort(athlete.swimThreshold, sport: .swim) ?? "–")")
            default: String(localized: "Threshold \(Format.effort(athlete.runThreshold, sport: .run) ?? "–")")
            }
        return Button {
            editsNumbers = true
        } label: {
            HStack {
                Label("Worked out for you", systemImage: "gauge.with.needle")
                Spacer()
                Text(text).foregroundStyle(Theme.secondary)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary)
            }
            .padding(16)
            .cardSurface()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("athlete")
    }

    private func exercises(_ workout: Workout) -> some View {
        Card("Exercises", symbol: "list.bullet") {
            ForEach(workout.exercises) { planned in
                let exercise = ExerciseLibrary[planned.exercise]
                NavigationLink(value: exercise) {
                    HStack(spacing: 14) {
                        ExerciseFigure(exercise: exercise, isPlaying: false).frame(width: 84, height: 70)
                            .background(Theme.raised.opacity(0.6), in: .rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(exercise?.name ?? "–").fontWeight(.semibold).lineLimit(2)
                            Text(planned.sentence(used: personal.workouts.used(planned.exercise)?.weight)).font(.subheadline)
                                .foregroundStyle(Theme.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                if planned.id != workout.exercises.last?.id { Divider().overlay(Theme.line) }
            }
        }
    }
}

extension Workout.PlannedExercise {
    /// "3 × 10 reps · 45 kg". The weight used last counts more than the one planned.
    func sentence(used: Double?) -> String {
        ["\(sets) × \(amount.text)", (used ?? weight).map(Format.weight)].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct BlockCard: View {
    var block: Workout.Block
    var sport: Sport
    var athlete: Athlete

    var body: some View {
        Card {
            if block.repeats > 1 {
                Text("\(block.repeats) times").font(.headline).foregroundStyle(Theme.accent)
            }
            ForEach(block.steps) { step in
                HStack(alignment: .center, spacing: 12) {
                    Capsule().fill(step.kind.color).frame(width: 4, height: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(step.length.text(sport)) \(Text(step.kind.title).foregroundStyle(Theme.secondary))").fontWeight(.semibold)
                        if let target = step.target.text(sport, athlete: athlete) {
                            Text(target).font(.subheadline).foregroundStyle(Theme.secondary)
                        }
                        if !step.note.isEmpty { Text(step.note).font(.subheadline).foregroundStyle(Theme.secondary) }
                    }
                    Spacer(minLength: 0)
                    if let drill = step.drill.flatMap({ DrillLibrary[$0] }) {
                        NavigationLink(value: drill) {
                            HStack(spacing: 8) {
                                Text(drill.name.local).font(.subheadline.weight(.medium)).multilineTextAlignment(.trailing).lineLimit(2).layoutPriority(1)
                                if let motion = SwimMotions[drill.id] {
                                    MotionView(motion: motion).frame(width: 92, height: 50).clipShape(.rect(cornerRadius: 9))
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
