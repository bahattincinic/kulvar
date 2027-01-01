import KulvarStats
import SwiftUI

/// What has to be arranged before a race. Each line can remind of itself.
struct ChecklistCard: View {
    var race: Race
    var now: Date
    @Environment(SessionStore.self) private var sessions
    @Environment(PersonalDataStore.self) private var personal
    @Environment(ReminderPlanner.self) private var reminders
    @State private var edited: Race.Task?
    @State private var isRefused = false

    /// What most races ask for. Adding one says that it is needed.
    private static let suggestions: [(id: String, title: LocalizedStringResource, symbol: String)] = [
        ("registration", "Registration", "pencil.and.list.clipboard"), ("stay", "Place to stay", "bed.double"),
        ("travel", "Travel", "airplane"), ("health", "Health certificate", "cross.case"),
        ("number", "Pick up the start number", "number"), ("gear", "Check the gear", "wrench.and.screwdriver"),
        ("food", "Food for the race", "fork.knife"),
    ]

    var body: some View {
        let open = Self.suggestions.filter { suggestion in !race.tasks.contains { $0.title == String(localized: suggestion.title) } }
        Card {
            CardHeader("Checklist", symbol: "checklist", color: Theme.good) {
                if !race.tasks.isEmpty { ChecklistCount(tasks: race.tasks).font(.subheadline) }
            }
            if race.tasks.isEmpty {
                Text("What does this race need? Tap what applies, or add your own.").foregroundStyle(Theme.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(race.tasks) { task in
                        row(task)
                        if task.id != race.tasks.last?.id { Divider().overlay(Theme.line) }
                    }
                }
            }
            WrappingRow {
                ForEach(open, id: \.id) { suggestion in
                    chip(suggestion.title, suggestion.symbol, "suggestion-\(suggestion.id)") {
                        save(Race.Task(title: String(localized: suggestion.title)))
                    }
                }
                chip("Add your own", "plus", "add-task") { edited = Race.Task(title: "") }
            }
            if race.daysLeft(now: now) > 0 {
                Divider().overlay(Theme.line)
                Toggle("Remind me a week and a day before", isOn: announcement).accessibilityIdentifier("announce-race")
            }
            if sessions.isDemo { Text("The demo sends no reminders.").font(.footnote).foregroundStyle(Theme.secondary) }
        }
        .sheet(item: $edited) { task in
            TaskEditor(task: task, race: race, now: now, save: save, delete: delete)
        }
        .remindersRefused($isRefused)
        .accessibilityRegion("checklist")
    }

    private func row(_ task: Race.Task) -> some View {
        HStack(spacing: 12) {
            Button {
                var changed = task
                changed.isDone.toggle()
                save(changed)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.title3).foregroundStyle(task.isDone ? Theme.good : Theme.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title).strikethrough(task.isDone).foregroundStyle(task.isDone ? Theme.secondary : Theme.text)
                        if !task.isDone, let day = task.reminder {
                            Label(Format.dayWithoutYear(day), systemImage: "bell")
                                .labelStyle(TightLabelStyle())
                                .font(.caption)
                                // The day has come, and it is still open.
                                .foregroundStyle(day <= now ? Theme.accent : Theme.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(task.isDone ? .isSelected : [])
            .accessibilityIdentifier("race-task")
            Button("Edit", systemImage: "ellipsis") { edited = task }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(Theme.secondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .accessibilityIdentifier("edit-task")
        }
    }

    private func chip(
        _ title: LocalizedStringResource, _ symbol: String, _ identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
            }
            .labelStyle(TightLabelStyle())
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.raised, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private var announcement: Binding<Bool> {
        Binding {
            race.isAnnounced
        } set: { isOn in
            change { $0.isAnnounced = isOn }
            if isOn, !sessions.isDemo { Task { isRefused = await !reminders.allow() } }
        }
    }

    private func save(_ task: Race.Task) {
        change { race in
            if let index = race.tasks.firstIndex(where: { $0.id == task.id }) { race.tasks[index] = task } else { race.tasks.append(task) }
        }
        if task.reminder != nil, !task.isDone, !sessions.isDemo { Task { isRefused = await !reminders.allow() } }
    }

    private func delete(_ task: Race.Task) { change { $0.tasks.removeAll { $0.id == task.id } } }

    private func change(_ body: (inout Race) -> Void) {
        var changed = race
        body(&changed)
        personal.races.save(changed)
    }
}

private struct TaskEditor: View {
    var task: Race.Task
    var race: Race
    var save: (Race.Task) -> Void
    var delete: (Race.Task) -> Void
    @State private var title: String
    @State private var reminds: Bool
    @State private var day: Date
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNaming: Bool
    private let days: ClosedRange<Date>

    init(
        task: Race.Task, race: Race, now: Date, save: @escaping (Race.Task) -> Void, delete: @escaping (Race.Task) -> Void
    ) {
        (self.task, self.race, self.save, self.delete) = (task, race, save, delete)
        let today = Calendar.training.startOfDay(for: now)
        // From tomorrow, because this morning may be over.
        let tomorrow = today.addingTimeInterval(86_400)
        days = min(task.reminder ?? tomorrow, tomorrow)...max(race.day, tomorrow)
        _title = State(initialValue: task.title)
        _reminds = State(initialValue: task.reminder != nil)
        _day = State(initialValue: task.reminder ?? min(today.addingTimeInterval(7 * 86_400), max(race.day, tomorrow)))
    }

    private var isNew: Bool { !race.tasks.contains { $0.id == task.id } }
    private var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Task", text: $title).focused($isNaming).accessibilityIdentifier("task-title")
                Section {
                    Toggle("Remind me", isOn: $reminds).accessibilityIdentifier("task-reminds")
                    if reminds {
                        DatePicker("Date", selection: $day, in: days, displayedComponents: .date).environment(\.timeZone, .gmt)
                    }
                } footer: {
                    if reminds { Text("The reminder comes at nine in the morning.") }
                }
                if !isNew {
                    Button("Delete task", role: .destructive) {
                        delete(task)
                        dismiss()
                    }
                    .accessibilityIdentifier("delete-task")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New task" : "Edit task")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(Race.Task(id: task.id, title: name, isDone: task.isDone, reminder: reminds ? day : nil))
                        dismiss()
                    }
                    .disabled(name.isEmpty)
                    .accessibilityIdentifier("save-task")
                }
            }
        }
        .onAppear { isNaming = isNew }
        #if os(iOS)
            .presentationDetents([.medium, .large])
        #else
            .frame(width: 400, height: 280)
        #endif
    }
}

extension View {
    /// Says where to allow reminders after they were turned down.
    fileprivate func remindersRefused(_ isShown: Binding<Bool>) -> some View {
        alert("Reminders are turned off", isPresented: isShown) {
        } message: {
            Text("Allow notifications for Kulvar in the system's settings, or no reminder will come.")
        }
    }
}
