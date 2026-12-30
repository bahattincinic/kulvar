import SwiftUI

/// Adds, removes and orders the overview's cards. Changes show behind it right away.
struct OverviewEditor: View {
    var layout: OverviewLayout
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("On the overview") {
                    ForEach(layout.cards) { card in
                        row(card) {
                            Button("Remove", systemImage: "minus.circle.fill") { withAnimation { layout.remove(card) } }
                                .foregroundStyle(Theme.secondary)
                                .accessibilityLabel("Remove \(String(localized: card.title))")
                                .accessibilityIdentifier("remove-\(card.rawValue)")
                        }
                        .contextMenu {
                            Button("Move up", systemImage: "arrow.up") { layout.move(card, by: -1) }
                                .disabled(card == layout.cards.first)
                            Button("Move down", systemImage: "arrow.down") { layout.move(card, by: 1) }
                                .disabled(card == layout.cards.last)
                        }
                    }
                    .onMove { layout.move(from: $0, to: $1) }
                }
                if !layout.available.isEmpty {
                    Section("Can be added") {
                        ForEach(layout.available) { card in
                            row(card) {
                                Button("Add", systemImage: "plus.circle.fill") { withAnimation { layout.add(card) } }
                                    .foregroundStyle(Theme.accent)
                                    .accessibilityLabel("Add \(String(localized: card.title))")
                                    .accessibilityIdentifier("add-\(card.rawValue)")
                            }
                        }
                    }
                }
                Text("Drag to change the order. Where there is room, small cards share a row with the one before or after them.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            .navigationTitle("Customize overview")
            #if os(iOS)
                .environment(\.editMode, .constant(.active))
                // A card added to a list that is already being edited gets no handle to drag it by.
                .id(Set(layout.cards))
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { withAnimation { layout.reset() } }
                        .disabled(layout.cards == OverviewCard.standard)
                        .accessibilityIdentifier("reset-overview")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("overview-done")
                }
            }
        }
        #if os(macOS)
            .frame(width: 420, height: 520)
        #endif
    }

    private func row(_ card: OverviewCard, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 12) {
            action().labelStyle(.iconOnly).buttonStyle(.borderless).imageScale(.large)
            Label { Text(card.title) } icon: { Image(systemName: card.symbol).foregroundStyle(Theme.secondary) }
            Spacer(minLength: 0)
            #if os(macOS)
                if layout.cards.contains(card) {
                    Image(systemName: "line.3.horizontal").foregroundStyle(Theme.secondary).accessibilityHidden(true)
                }
            #endif
        }
        .padding(.vertical, 3)
    }
}

extension OverviewCard {
    var title: LocalizedStringResource {
        switch self {
        case .week: "Total time"
        case .sports: "Sports"
        case .daily: "Daily"
        case .year: "Distance this year"
        case .races: "Races"
        case .goals: "Goals"
        case .recentWeeks: "Two-week calendar"
        case .calendar: "Last 12 months"
        case .latest: "Latest"
        case .form: "Form"
        case .volume: "Weekly volume"
        case .records: "Newest records"
        }
    }

    var symbol: String {
        switch self {
        case .week: "stopwatch"
        case .sports: "figure.run"
        case .daily: "calendar.day.timeline.left"
        case .year: "chart.line.uptrend.xyaxis"
        case .races: "flag.checkered"
        case .goals: "target"
        case .recentWeeks: "calendar"
        case .calendar: "square.grid.3x3.fill"
        case .latest: "list.bullet"
        case .form: "waveform.path.ecg"
        case .volume: "chart.bar.fill"
        case .records: "trophy.fill"
        }
    }
}
