import KulvarModel
import KulvarStats
import SwiftUI

struct RaceEditor: View {
    /// A line of its own, so that typing does not change which field it is.
    private struct GoalLine: Identifiable {
        let id = UUID()
        var text = ""
    }

    private let race: Race
    private let onSave: () -> Void
    @State private var title: String
    @State private var day: Date
    @State private var kind: Race.Kind
    @State private var note: String
    @State private var place: String
    @State private var goals: [GoalLine]
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNaming: Bool
    @FocusState private var focusedGoal: UUID?

    init(race: Race, onSave: @escaping () -> Void = {}) {
        self.race = race
        self.onSave = onSave
        _title = State(initialValue: race.title)
        _day = State(initialValue: race.day)
        _kind = State(initialValue: race.kind)
        _note = State(initialValue: race.note)
        _place = State(initialValue: race.place)
        _goals = State(initialValue: race.goals.map { GoalLine(text: $0) })
    }

    private var isNew: Bool { !personal.races.all.contains { $0.id == race.id } }
    private var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $title).focused($isNaming).accessibilityIdentifier("race-title")
                    DatePicker("Date", selection: $day, displayedComponents: .date)
                        // Race days are kept in UTC, like every local time in Kulvar.
                        .environment(\.timeZone, .gmt)
                    Picker("Type", selection: $kind) {
                        ForEach([Sport.run, .ride, .multisport, .swim, .other]) { sport in
                            Section {
                                ForEach(Race.Kind.allCases.filter { $0.sport == sport }) { Text($0.title).tag($0) }
                            } header: {
                                Text(sport.title)
                            }
                        }
                    }
                    .accessibilityIdentifier("race-type")
                    TextField("Place", text: $place).accessibilityIdentifier("race-place")
                    TextField("Description", text: $note, axis: .vertical).lineLimit(1...4)
                }
                Section {
                    ForEach($goals) { $goal in
                        HStack {
                            TextField("Goal", text: $goal.text, prompt: Text("Under 3:30"))
                                .labelsHidden()
                                .focused($focusedGoal, equals: goal.id)
                                .accessibilityIdentifier("race-goal")
                            Button("Delete goal", systemImage: "minus.circle.fill") { goals.removeAll { $0.id == goal.id } }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.plain)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    Button("Add goal", systemImage: "plus") {
                        let line = GoalLine()
                        goals.append(line)
                        focusedGoal = line.id
                    }
                    .accessibilityIdentifier("add-race-goal")
                } header: {
                    Text("Goals for this race")
                }
                if !isNew {
                    Button("Delete race", role: .destructive) {
                        personal.races.remove(race)
                        dismiss()
                    }
                    .accessibilityIdentifier("delete-race")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New race" : "Edit race")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(name.isEmpty).accessibilityIdentifier("save-race")
                }
            }
        }
        .onAppear { isNaming = isNew && title.isEmpty }
        #if os(macOS)
            .frame(width: 440, height: 460)
        #endif
    }

    private func save() {
        let goals = goals.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        personal.races.save(
            Race(
                id: race.id, title: name, on: day, kind: kind,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines), goals: goals,
                place: place.trimmingCharacters(in: .whitespacesAndNewlines), tasks: race.tasks, isAnnounced: race.isAnnounced, recording: race.recording,
                recordingStart: race.recordingStart))
        onSave()
        dismiss()
    }
}
