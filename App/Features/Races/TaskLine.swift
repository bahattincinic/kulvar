import KulvarStats
import SwiftUI

/// A task away from its race: a tick to give it, whose it is, and by when.
struct TaskLine: View {
    var item: OpenTask
    var now: Date
    /// Called with the task before it is ticked or opened again.
    var onChange: (OpenTask) -> Void = { _ in }
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        let isDone = item.task.isDone
        Button {
            onChange(item)
            withAnimation { personal.races.toggle(item.task, of: item.race) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(isDone ? Theme.good : Theme.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.task.title).strikethrough(isDone).foregroundStyle(isDone ? Theme.secondary : Theme.text)
                    Text(item.race.title).font(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if item.isDue(now: now) {
                    Label("Due", systemImage: "exclamationmark.circle.fill").foregroundStyle(Theme.accent)
                        .labelStyle(TightLabelStyle()).font(.subheadline.weight(.semibold)).fixedSize()
                } else if !isDone, item.task.reminder != nil {
                    Text(Format.dayWithoutYear(item.due)).font(.subheadline).foregroundStyle(Theme.secondary).fixedSize()
                }
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isDone ? .isSelected : [])
        .accessibilityIdentifier("open-task")
    }
}

extension SavedList<Race> {
    /// Ticks a task, or opens it again.
    func toggle(_ task: Race.Task, of race: Race) {
        guard var changed = all.first(where: { $0.id == race.id }),
            let index = changed.tasks.firstIndex(where: { $0.id == task.id })
        else { return }
        changed.tasks[index].isDone.toggle()
        save(changed)
    }
}
