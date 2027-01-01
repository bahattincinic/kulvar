import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

/// Puts a workout together: exercises with their sets for strength, blocks of steps for everything else.
struct WorkoutEditor: View {
    @State private var draft: WorkoutDraft
    @State private var path = NavigationPath()
    @State private var asksToLeave = false
    #if os(macOS)
        @State private var reordering = Reordering<Workout.Step.ID>()
    #endif
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.dismiss) private var dismiss

    private enum Page: Hashable {
        case exercises
        case step(Workout.Step.ID)
        case drills(Workout.Step.ID)
    }

    init(workout: Workout) {
        _draft = State(initialValue: WorkoutDraft(workout))
    }

    private var isNew: Bool { personal.workouts[draft.original.id] == nil }
    private var workout: Workout {
        get { draft.workout }
        nonmutating set { draft.workout = newValue }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    TextField("Name", text: $draft.workout.title, prompt: Text(draft.defaultTitle)).accessibilityIdentifier("workout-title")
                    TextField("Note", text: $draft.workout.note, axis: .vertical).lineLimit(1...4)
                    if workout.sport == .swim {
                        Picker(
                            "Pool length",
                            selection: Binding {
                                workout.poolLength ?? 0
                            } set: {
                                workout.poolLength = $0 == 0 ? nil : $0
                            }
                        ) {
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
                case .step(let step):
                    if let binding = draft.binding(step) {
                        StepEditor(
                            step: binding, sport: workout.sport, poolLength: workout.poolLength,
                            chooseDrill: { path.append(Page.drills(step)) },
                            delete: {
                                path.removeLast()
                                draft.remove(step)
                            })
                    }
                case .drills(let step):
                    DrillLibraryView { drill in
                        draft.binding(step)?.wrappedValue.drill = drill.id
                        path.removeLast()
                    }
                }
            }
            .navigationDestination(for: Exercise.self) { ExerciseView(exercise: $0, pick: add) }
            .navigationDestination(for: Drill.self) { DrillView(drill: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if !draft.hasChanged { dismiss() } else { asksToLeave = true } }
                        .confirmationDialog("Discard your changes?", isPresented: $asksToLeave, titleVisibility: .visible) {
                            Button("Discard changes", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(draft.isEmpty).accessibilityIdentifier("save-workout")
                }
            }
        }
        .interactiveDismissDisabled(draft.hasChanged)
        #if os(macOS)
            .frame(width: 720, height: 680)
        #endif
    }

    private func save() {
        personal.workouts.save(draft.finished())
        dismiss()
    }

    // MARK: Strength

    @ViewBuilder private var exercises: some View {
        ForEach($draft.workout.exercises) { $planned in
            Section {
                PlannedExerciseFields(planned: $planned)
            } header: {
                header(ExerciseLibrary[planned.exercise]?.name ?? "–", at: workout.exercises.firstIndex { $0.id == planned.id } ?? 0, in: $draft.workout.exercises)
            }
        }
        Section {
            NavigationLink(value: Page.exercises) { Label("Add exercise", systemImage: "plus").foregroundStyle(Theme.accent) }
                .accessibilityIdentifier("add-exercise")
        }
    }

    private func add(_ exercise: Exercise) {
        draft.add(exercise, weight: personal.workouts.used(exercise.id)?.weight)
        path = NavigationPath()
    }

    // MARK: Blocks

    @ViewBuilder private var blocks: some View {
        ForEach($draft.workout.blocks) { $block in
            Section {
                Stepper(value: $block.repeats, in: 1...50) {
                    Text(block.repeats == 1 ? "Once" : "\(block.repeats) times").fontWeight(.medium)
                }
                ForEach(block.steps) { step in
                    let link = NavigationLink(value: Page.step(step.id)) {
                        StepLine(step: step, sport: workout.sport, athlete: personal.workouts.athlete)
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
                Button("Add step", systemImage: "plus") { draft.addStep(to: block.id) }
            } header: {
                header(
                    String(localized: "Part \((workout.blocks.firstIndex { $0.id == block.id } ?? 0) + 1)"),
                    at: workout.blocks.firstIndex { $0.id == block.id } ?? 0, in: $draft.workout.blocks)
            }
        }
        Section {
            Button("Add part", systemImage: "plus") { draft.addPart() }
                .accessibilityIdentifier("add-part")
        }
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
