import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

/// Puts a workout together: exercises with their sets for strength, blocks of steps for everything else.
struct WorkoutEditor: View {
    @State private var workout: Workout
    @State private var path = NavigationPath()
    @State private var asksToLeave = false
    #if os(macOS)
        @State private var reordering = Reordering<Workout.Step.ID>()
    #endif
    private let original: Workout
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private enum Page: Hashable {
        case exercises
        case step(block: Workout.Block.ID, step: Workout.Step.ID)
        case drills(block: Workout.Block.ID, step: Workout.Step.ID)
    }

    init(workout: Workout) {
        original = workout
        _workout = State(initialValue: workout)
    }

    private var isNew: Bool { model.workouts[original.id] == nil }
    private var isEmpty: Bool { workout.exercises.isEmpty && workout.blocks.allSatisfy(\.steps.isEmpty) && workout.route == nil }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    TextField("Name", text: $workout.title, prompt: Text(defaultTitle)).accessibilityIdentifier("workout-title")
                    TextField("Note", text: $workout.note, axis: .vertical).lineLimit(1...4)
                    if workout.sport == .swim {
                        Picker("Pool length", selection: Binding { workout.poolLength ?? 0 } set: { workout.poolLength = $0 == 0 ? nil : $0 }) {
                            ForEach([20.0, 25, 33, 50], id: \.self) { Text(Format.metres($0)).tag($0) }
                            Text("Open water").tag(0.0)
                        }
                    }
                }
                if workout.sport == .strength { exercises } else { blocks }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New workout" : "Edit workout")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .exercises: ExerciseLibraryView(pick: add)
                case .step(let block, let step):
                    if let binding = binding(block, step) {
                        StepEditor(
                            step: binding, sport: workout.sport, poolLength: workout.poolLength,
                            chooseDrill: { path.append(Page.drills(block: block, step: step)) },
                            delete: {
                                path.removeLast()
                                remove(step: step)
                            })
                    }
                case .drills(let block, let step):
                    DrillLibraryView { drill in
                        binding(block, step)?.wrappedValue.drill = drill.id
                        path.removeLast()
                    }
                }
            }
            .navigationDestination(for: Exercise.self) { ExerciseView(exercise: $0, pick: add) }
            .navigationDestination(for: Drill.self) { DrillView(drill: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if workout == original { dismiss() } else { asksToLeave = true } }
                        .confirmationDialog("Discard your changes?", isPresented: $asksToLeave, titleVisibility: .visible) {
                            Button("Discard changes", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(isEmpty).accessibilityIdentifier("save-workout")
                }
            }
        }
        .interactiveDismissDisabled(workout != original)
        #if os(macOS)
            .frame(width: 720, height: 680)
        #endif
    }

    private var defaultTitle: String { String(localized: workout.sport.title) }

    private func save() {
        workout.title = workout.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if workout.title.isEmpty { workout.title = defaultTitle }
        workout.blocks.removeAll(where: \.steps.isEmpty)
        model.workouts.save(workout)
        dismiss()
    }

    // MARK: Strength

    @ViewBuilder private var exercises: some View {
        ForEach($workout.exercises) { $planned in
            Section {
                PlannedExerciseFields(planned: $planned)
            } header: {
                header(ExerciseLibrary[planned.exercise]?.name ?? "–", at: workout.exercises.firstIndex { $0.id == planned.id } ?? 0, in: $workout.exercises)
            }
        }
        Section {
            NavigationLink(value: Page.exercises) { Label("Add exercise", systemImage: "plus").foregroundStyle(Theme.accent) }
                .accessibilityIdentifier("add-exercise")
        }
    }

    private func add(_ exercise: Exercise) {
        let used = model.workouts.used(exercise.id)
        workout.exercises.append(
            Workout.PlannedExercise(
                exercise: exercise.id, amount: exercise.isHeld ? .seconds(30) : .repetitions(10),
                weight: exercise.gear.hasWeight ? used?.weight ?? 10 : nil))
        path = NavigationPath()
    }

    // MARK: Blocks

    @ViewBuilder private var blocks: some View {
        ForEach($workout.blocks) { $block in
            Section {
                Stepper(value: $block.repeats, in: 1...50) {
                    Text(block.repeats == 1 ? "Once" : "\(block.repeats) times").fontWeight(.medium)
                }
                ForEach(block.steps) { step in
                    let link = NavigationLink(value: Page.step(block: block.id, step: step.id)) {
                        StepLine(step: step, sport: workout.sport, athlete: model.workouts.athlete)
                    }
                    .accessibilityIdentifier("edit-step")
                    #if os(macOS)
                        HStack(spacing: 12) {
                            Image(systemName: "line.3.horizontal").foregroundStyle(Theme.secondary).padding(.vertical, 6)
                                .reorderHandle(step.id, in: reordering, order: block.steps.map(\.id)) {
                                    block.steps.move(fromOffsets: $0, toOffset: $1)
                                }
                                .help("Drag to change the order")
                                .accessibilityHidden(true)
                            link
                        }
                        .reorderable(step.id, in: reordering)
                    #else
                        link
                    #endif
                }
                #if os(iOS)
                    .onDelete { block.steps.remove(atOffsets: $0) }
                    .onMove { block.steps.move(fromOffsets: $0, toOffset: $1) }
                #endif
                Button("Add step", systemImage: "plus") {
                    let previous = block.steps.last
                    block.steps.append(
                        previous?.kind == .work
                            ? Workout.Step(workout.sport == .swim ? .rest : .recovery, .time(workout.sport == .swim ? 15 : 120))
                            : Workout.Step(.work, workout.sport == .swim ? .distance(50) : .time(300)))
                }
            } header: {
                header(
                    String(localized: "Part \((workout.blocks.firstIndex { $0.id == block.id } ?? 0) + 1)"),
                    at: workout.blocks.firstIndex { $0.id == block.id } ?? 0, in: $workout.blocks)
            }
        }
        Section {
            Button("Add part", systemImage: "plus") {
                let work: Workout.Length = workout.sport == .swim ? .distance(100) : .time(300)
                let pause = workout.sport == .swim ? Workout.Step(.rest, .time(20)) : Workout.Step(.recovery, .time(120))
                // Before the cool-down, which people want to keep at the end.
                let end = workout.blocks.last?.steps.first?.kind == .coolDown ? workout.blocks.count - 1 : workout.blocks.count
                workout.blocks.insert(Workout.Block(repeats: 4, steps: [Workout.Step(.work, work), pause]), at: end)
            }
            .accessibilityIdentifier("add-part")
        }
    }

    private func binding(_ block: Workout.Block.ID, _ step: Workout.Step.ID) -> Binding<Workout.Step>? {
        guard let b = workout.blocks.firstIndex(where: { $0.id == block }),
            let s = workout.blocks[b].steps.firstIndex(where: { $0.id == step })
        else { return nil }
        let current = workout.blocks[b].steps[s]
        return Binding {
            // The step can be gone while its page still slides away.
            workout.blocks.indices.contains(b) && workout.blocks[b].steps.indices.contains(s) ? workout.blocks[b].steps[s] : current
        } set: {
            if workout.blocks.indices.contains(b), workout.blocks[b].steps.indices.contains(s) { workout.blocks[b].steps[s] = $0 }
        }
    }

    private func remove(step: Workout.Step.ID) {
        for index in workout.blocks.indices { workout.blocks[index].steps.removeAll { $0.id == step } }
    }

    private func header<Item: Identifiable>(_ title: String, at index: Int, in items: Binding<[Item]>) -> some View {
        HStack {
            Text(title).font(.headline).foregroundStyle(Theme.text).textCase(nil).lineLimit(2)
            Spacer()
            Menu("Change \(title)", systemImage: "ellipsis.circle") {
                Button("Move up", systemImage: "arrow.up") { items.wrappedValue.swapAt(index, index - 1) }.disabled(index == 0)
                Button("Move down", systemImage: "arrow.down") { items.wrappedValue.swapAt(index, index + 1) }
                    .disabled(index >= items.wrappedValue.count - 1)
                Button("Remove", systemImage: "trash", role: .destructive) { items.wrappedValue.remove(at: index) }
            }
            .labelStyle(.iconOnly)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .font(.title3)
            .foregroundStyle(Theme.accent)
            .frame(minWidth: 44, minHeight: 32)
        }
    }
}

extension Exercise {
    /// Held for a time rather than repeated.
    var isHeld: Bool { [.plank, .sidePlank].contains(movement?.pattern) || movement?.pattern == .run || name.localizedStandardContains("stretch") }
}

private struct PlannedExerciseFields: View {
    @Binding var planned: Workout.PlannedExercise

    var body: some View {
        let gear = ExerciseLibrary[planned.exercise]?.gear ?? .other
        Stepper(value: $planned.sets, in: 1...20) { line("Sets", planned.sets.formatted()) }
        switch planned.amount {
        case .repetitions(let count):
            Stepper(value: Binding { count } set: { planned.amount = .repetitions($0) }, in: 1...100) { line("Repetitions", count.formatted()) }
        case .seconds(let seconds):
            Stepper(value: Binding { seconds } set: { planned.amount = .seconds($0) }, in: 5...3600, step: 5) {
                line("Time", Workout.Length.time(seconds))
            }
        }
        if gear.hasWeight || planned.weight != nil {
            Stepper(value: Binding { planned.weight ?? 0 } set: { planned.weight = $0 > 0 ? $0 : nil }, in: 0...500, step: gear.weightStep) {
                line("Weight", planned.weight.map(Format.weight) ?? "–")
            }
        }
        Stepper(value: $planned.rest, in: 0...600, step: 15) { line("Rest", planned.rest > 0 ? Workout.Length.time(planned.rest) : "–") }
        Toggle("By time", isOn: Binding { if case .seconds = planned.amount { true } else { false } } set: { planned.amount = $0 ? .seconds(30) : .repetitions(10) })
    }

    private func line(_ title: LocalizedStringResource, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
    }
}

private struct StepLine: View {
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

/// One step: what it is, how long, and how hard.
private struct StepEditor: View {
    @Binding var step: Workout.Step
    var sport: Sport
    var poolLength: Double?
    var chooseDrill: () -> Void
    var delete: () -> Void
    @Environment(AppModel.self) private var model

    private enum Measure: Hashable { case time, distance, open }
    private enum Aim: Hashable { case none, power, heartRate, speed }

    var body: some View {
        Form {
            Section {
                Picker("Kind", selection: $step.kind) { ForEach(Workout.Kind.allCases, id: \.self) { Text($0.title).tag($0) } }
                Picker("Measured by", selection: measure) {
                    Text("Time").tag(Measure.time)
                    if step.kind != .rest { Text("Distance").tag(Measure.distance) }
                    Text("Until you press lap").tag(Measure.open)
                }
                switch step.length {
                case .time(let seconds):
                    Ladder(title: "Time", value: Binding { seconds } set: { step.length = .time($0) }, step: timeStep, range: 5...21_600) {
                        Workout.Length.time($0)
                    }
                case .distance(let metres):
                    Ladder(title: "Distance", value: Binding { metres } set: { step.length = .distance($0) }, step: distanceStep, range: 25...300_000) {
                        Workout.Length.distance($0).text(sport)
                    }
                case .open: EmptyView()
                }
            }
            if step.kind != .rest {
                Section {
                    Picker("How hard", selection: aim) {
                        Text("By feel").tag(Aim.none)
                        if sport == .ride { Text("Power").tag(Aim.power) }
                        Text(sport == .ride ? "Speed" : "Pace").tag(Aim.speed)
                        if sport != .swim { Text("Heart rate").tag(Aim.heartRate) }
                    }
                    limits
                } footer: {
                    if sport == .ride, case .power = step.target {
                        Text(model.workouts.athlete.ftp.map { "Shares of your FTP, \(Format.whole($0)) W." } ?? "Shares of your FTP. Set it on the workout's page to see watts.")
                    }
                }
            }
            if sport == .swim, step.kind != .rest {
                Section {
                    if let drill = step.drill.flatMap({ DrillLibrary[$0] }) {
                        if let motion = SwimMotions[drill.id] {
                            MotionView(motion: motion).frame(height: 150).listRowInsets(EdgeInsets())
                        }
                        Text(drill.name.local).fontWeight(.semibold)
                        Button("Remove drill", role: .destructive) { step.drill = nil }
                    }
                    Button(step.drill == nil ? "Choose a drill" : "Choose another drill", action: chooseDrill).accessibilityIdentifier("choose-drill")
                }
            }
            Section {
                TextField("Note", text: $step.note, axis: .vertical)
                Button("Delete step", role: .destructive, action: delete)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(step.kind.title))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var measure: Binding<Measure> {
        Binding {
            switch step.length {
            case .time: .time
            case .distance: .distance
            case .open: .open
            }
        } set: {
            step.length =
                switch $0 {
                case .time: .time(step.kind == .rest ? 20 : 300)
                case .distance: .distance(sport == .swim ? 100 : sport == .ride ? 5000 : 1000)
                case .open: .open
                }
        }
    }

    private var aim: Binding<Aim> {
        Binding {
            switch step.target {
            case .none: .none
            case .power: .power
            case .heartRate: .heartRate
            case .speed: .speed
            }
        } set: {
            let athlete = model.workouts.athlete
            step.target =
                switch $0 {
                case .none: .none
                case .power: .power(0.88, 0.94)
                case .heartRate: .heartRate(140, 150)
                case .speed:
                    switch sport {
                    case .run: .speed(1000 / (1000 / athlete.runThreshold + 10), athlete.runThreshold)
                    case .swim: .speed(100 / (100 / athlete.swimThreshold + 5), athlete.swimThreshold)
                    default: .speed(28 / 3.6, 32 / 3.6)
                    }
                }
        }
    }

    @ViewBuilder private var limits: some View {
        switch step.target {
        case .none: EmptyView()
        case .power(let low, let high):
            Ladder(title: "From", value: Binding { low * 100 } set: { step.target = .power($0 / 100, max($0 / 100, high)) }, step: { _ in 1 }, range: 20...250) { "\(Format.whole($0))%" }
            Ladder(title: "To", value: Binding { high * 100 } set: { step.target = .power(min($0 / 100, low), $0 / 100) }, step: { _ in 1 }, range: 20...250) { "\(Format.whole($0))%" }
        case .heartRate(let low, let high):
            Ladder(title: "From", value: Binding { low } set: { step.target = .heartRate($0, max($0, high)) }, step: { _ in 1 }, range: 60...230) { "\(Format.whole($0)) bpm" }
            Ladder(title: "To", value: Binding { high } set: { step.target = .heartRate(min($0, low), $0) }, step: { _ in 1 }, range: 60...230) { "\(Format.whole($0)) bpm" }
        case .speed(let low, let high):
            if sport == .ride {
                Ladder(title: "From", value: Binding { low * 3.6 } set: { step.target = .speed($0 / 3.6, max($0 / 3.6, high)) }, step: { _ in 1 }, range: 5...90) { "\(Format.whole($0)) km/h" }
                Ladder(title: "To", value: Binding { high * 3.6 } set: { step.target = .speed(min($0 / 3.6, low), $0 / 3.6) }, step: { _ in 1 }, range: 5...90) { "\(Format.whole($0)) km/h" }
            } else {
                // In seconds for each kilometre or 100 metres, so the faster end is the smaller number.
                let unit = sport == .swim ? 100.0 : 1000
                let pace = { (value: Double) in "\(Format.clock(value)) \(Format.effortUnit(sport))" }
                Ladder(title: "Fastest", value: Binding { (unit / high).rounded() } set: { step.target = .speed(min(low, unit / $0), unit / $0) }, step: { _ in 1 }, range: sport == .swim ? 45...300 : 140...900, label: pace)
                Ladder(title: "Slowest", value: Binding { (unit / low).rounded() } set: { step.target = .speed(unit / $0, max(high, unit / $0)) }, step: { _ in 1 }, range: sport == .swim ? 45...300 : 140...900, label: pace)
            }
        }
    }

    private func timeStep(_ value: Double) -> Double { value < 60 ? 5 : value < 300 ? 15 : value < 1200 ? 60 : 300 }

    private func distanceStep(_ value: Double) -> Double {
        if sport == .swim { return poolLength ?? 50 }
        return value < 1000 ? 100 : value < 5000 ? 500 : 1000
    }
}

/// A stepper whose steps grow with the value, so that a minute and an hour are both a few taps away.
private struct Ladder: View {
    var title: LocalizedStringResource
    @Binding var value: Double
    var step: (Double) -> Double
    var range: ClosedRange<Double>
    var label: (Double) -> String

    var body: some View {
        Stepper {
            HStack {
                Text(title)
                Spacer()
                Text(label(value)).fontWeight(.semibold).monospacedDigit()
            }
        } onIncrement: {
            let size = step(value)
            value = min(range.upperBound, ((value / size).rounded(.down) + 1) * size)
        } onDecrement: {
            let size = step(value - 0.001)
            value = max(range.lowerBound, ((value / size).rounded(.up) - 1) * size)
        }
    }
}
