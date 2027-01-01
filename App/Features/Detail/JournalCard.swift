import KulvarModel
import KulvarStats
import SwiftUI

/// What the person adds to an activity by hand.
struct JournalCard: View {
    var activity: Activity
    @Environment(PersonalDataStore.self) private var personal
    @State private var isWriting = false

    var body: some View {
        let note = personal.journal.journal.note(activity)
        Card {
            Button {
                isWriting = true
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    IconCircle(symbol: "square.and.pencil", color: Theme.accent)
                    Text(note.isEmpty ? String(localized: "Add a note") : note)
                        .foregroundStyle(note.isEmpty ? Theme.secondary : Theme.text)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(note.isEmpty ? Text("Add a note") : Text("Note: \(note)"))
            .accessibilityIdentifier("note")
            Divider().overlay(Theme.line)
            GearMenu(activity: activity)
            Divider().overlay(Theme.line)
            RaceRows(activity: activity)
            if personal.journal.failedToSave {
                Label("This could not be saved. Check the free space on this device.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(Theme.accent)
            }
        }
        .sheet(isPresented: $isWriting) {
            NoteEditor(text: note) { text in personal.journal.change(activity) { $0.note = text } }
        }
        .accessibilityRegion("journal")
    }
}

private struct NoteEditor: View {
    @State var text: String
    var save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .focused($isTyping)
                .padding(12)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("How did it feel? What should you remember?")
                            .foregroundStyle(Theme.secondary)
                            .padding(.horizontal, 17)
                            .padding(.vertical, isMac ? 12 : 20)
                            .allowsHitTesting(false)
                    }
                }
                .accessibilityIdentifier("note-text")
                .navigationTitle("Note")
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            save(text.trimmingCharacters(in: .whitespacesAndNewlines))
                            dismiss()
                        }
                        .accessibilityIdentifier("save-note")
                    }
                }
        }
        .onAppear { isTyping = true }
        #if os(macOS)
            .frame(width: 440, height: 300)
        #else
            .presentationDetents([.medium, .large])
        #endif
    }

    private var isMac: Bool {
        #if os(macOS)
            true
        #else
            false
        #endif
    }
}

/// Marks an activity as a race, and says which one of the plan it was.
private struct RaceRows: View {
    var activity: Activity
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var added: Race?

    var body: some View {
        let isRace = personal.isRace(activity, among: training.activities)
        Toggle(
            isOn: Binding {
                isRace
            } set: {
                personal.setIsRace($0, for: activity, among: training.activities)
            }
        ) {
            HStack(spacing: 12) {
                IconCircle(symbol: "flag.checkered", color: isRace ? Theme.speed : Theme.secondary)
                Text("This was a race").foregroundStyle(isRace ? Theme.text : Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .tint(Theme.speed)
        .accessibilityIdentifier("is-race")
        if isRace {
            let race = personal.race(of: activity, among: training.activities)
            HStack(spacing: 12) {
                Menu {
                    ForEach(offered(race)) { item in
                        Button {
                            personal.link(activity, to: item, among: training.activities)
                        } label: {
                            let title = "\(item.title) · \(Format.shortDay(item.day))"
                            if item.id == race?.id { Label(title, systemImage: "checkmark") } else { Text(title) }
                        }
                    }
                    if race != nil { Button("None of these") { personal.link(activity, to: nil, among: training.activities) } }
                    Divider()
                    if race == nil { Button("Add it to the plan", systemImage: "plus") { added = Race(for: activity) } }
                } label: {
                    HStack(spacing: 8) {
                        Text(race?.title ?? String(localized: "Match it with a race of the plan"))
                            .foregroundStyle(race == nil ? Theme.accent : Theme.text).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 36)
                    .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityIdentifier("activity-race")
                if let race {
                    NavigationLink(value: RaceLink(id: race.id)) { Text("Open").font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("open-race")
                }
            }
            .padding(.leading, 48)
            .sheet(item: $added) { race in
                RaceEditor(race: race) { personal.journal.change(activity) { $0.isRace = true } }
            }
        }
    }

    /// The races nearest to the day, the one of that day first.
    private func offered(_ race: Race?) -> [Race] {
        let near = personal.races.all.sorted {
            abs($0.day.timeIntervalSince(activity.localStart)) < abs($1.day.timeIntervalSince(activity.localStart))
        }
        return near.prefix(6) + near.dropFirst(6).filter { $0.id == race?.id }
    }
}
