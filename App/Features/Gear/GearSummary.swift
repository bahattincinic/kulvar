import KulvarModel
import KulvarStats
import SwiftUI

/// The gear used last, on the plan.
struct GearSummary: View {
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Gear?

    var body: some View {
        let used = personal.journal.journal.use(training.activities).filter { !$0.gear.isRetired }.latestFirst
        Card {
            PlanHeader(title: "Gear", symbol: "shoe.2.fill", color: Theme.good, page: .gear, identifier: "plan-gear")
            if used.isEmpty {
                Text("Add your shoes and bikes, and see how far each has taken you.").foregroundStyle(Theme.secondary)
                Button("Add gear") { edited = Gear(kind: .shoes) }.buttonStyle(.bordered).accessibilityIdentifier("add-first-gear")
            } else {
                VStack(spacing: 0) {
                    ForEach(used.prefix(3), id: \.gear.id) { GearRow(use: $0) }
                }
            }
        }
        .sheet(item: $edited) { GearEditor(gear: $0) }
        .accessibilityRegion("gear-card")
    }
}

/// Says what an activity was done with, and changes it.
struct GearMenu: View {
    var activity: Activity
    @Environment(PersonalDataStore.self) private var personal
    @State private var added: Gear?

    var body: some View {
        let journal = personal.journal.journal
        let gear = journal.gear(for: activity)
        let choice = journal.entry(activity).gear
        // What suits the sport comes first. Retired gear can still be right for an old activity.
        let offered = journal.gear.filter { !$0.isRetired || $0.id == gear?.id }
            .sorted { suits($0) && !suits($1) }
        Menu {
            ForEach(offered) { item in
                button(item.title, isChosen: item.id == gear?.id) { choose(.gear(item.id)) }
            }
            if !offered.isEmpty {
                button(String(localized: "No gear"), isChosen: gear == nil) { choose(.none) }
                if choice != .automatic {
                    Button("Use the default", systemImage: "arrow.uturn.backward") { choose(.automatic) }
                }
                Divider()
            }
            Button("Add gear", systemImage: "plus") { added = Gear(kind: activity.sport == .ride ? .bike : .shoes) }
        } label: {
            HStack(spacing: 12) {
                IconCircle(symbol: gear?.kind.symbol ?? "shoe.2.fill", color: gear.map { Theme.color($0.kind) } ?? Theme.secondary)
                Text(gear?.title ?? String(localized: "Choose gear")).foregroundStyle(gear == nil ? Theme.secondary : Theme.text).lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
            }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel(gear.map { Text("Gear: \($0.title)") } ?? Text("Choose gear"))
        .accessibilityIdentifier("activity-gear")
        .sheet(item: $added) { gear in GearEditor(gear: gear) { choose(.gear($0.id)) } }
    }

    private func suits(_ gear: Gear) -> Bool { gear.kind.sports.contains(activity.sport) }

    private func choose(_ choice: Journal.GearChoice) { personal.journal.change(activity) { $0.gear = choice } }

    @ViewBuilder private func button(_ title: String, isChosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if isChosen { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }
}
