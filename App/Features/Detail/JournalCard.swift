import KulvarModel
import KulvarStats
import SwiftUI

/// What the person adds to an activity by hand.
struct JournalCard: View {
    var activity: Activity
    @Environment(AppModel.self) private var model
    @State private var isWriting = false

    var body: some View {
        let note = model.journal.journal.note(activity)
        Card {
            Button { isWriting = true } label: {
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
            if model.journal.failedToSave {
                Label("This could not be saved. Check the free space on this device.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(Theme.accent)
            }
        }
        .sheet(isPresented: $isWriting) {
            NoteEditor(text: note) { text in model.journal.change(activity) { $0.note = text } }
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
