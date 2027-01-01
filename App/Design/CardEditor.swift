import SwiftUI

/// Adds, removes and orders the cards of a screen. Changes show behind it right away.
struct CardEditor<Card: ScreenCard>: View {
    var title: LocalizedStringResource
    var layout: CardLayout<Card>
    /// The screen, as tests know it.
    var identifier: String
    @Environment(\.dismiss) private var dismiss
    #if os(macOS)
        @State private var reordering = Reordering<String>()
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Section("Shown") {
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
                        #if os(macOS)
                            .reorderHandle(card.id, in: reordering, order: layout.cards.map(\.id)) { layout.move(from: $0, to: $1) }
                            .reorderable(card.id, in: reordering)
                        #endif
                    }
                    #if os(iOS)
                        .onMove { layout.move(from: $0, to: $1) }
                    #endif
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
            .formStyle(.grouped)
            .navigationTitle(Text(title))
            #if os(iOS)
                .environment(\.editMode, .constant(.active))
                // A card added to a list that is already being edited gets no handle to drag it by.
                .id(Set(layout.cards))
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { withAnimation { layout.reset() } }
                        .disabled(layout.isStandard)
                        .accessibilityIdentifier("reset-\(identifier)")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("\(identifier)-done")
                }
            }
        }
        #if os(macOS)
            .frame(width: 420, height: 520)
        #endif
    }

    private func row(_ card: Card, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 12) {
            action().labelStyle(.iconOnly).buttonStyle(.borderless).imageScale(.large)
            Label {
                Text(card.title)
            } icon: {
                Image(systemName: card.symbol).foregroundStyle(Theme.secondary)
            }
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
        case .progress: "Last 12 weeks"
        case .recovery: .recovery
        case .weight: .bodyWeight
        case .intensity: "Easy and hard"
        case .play: "Quick start"
        case .rhythm: "Consistency"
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
        case .progress: "point.topleft.down.to.point.bottomright.curvepath"
        case .recovery: "moon.zzz.fill"
        case .weight: "scalemass.fill"
        case .intensity: "gauge.with.dots.needle.50percent"
        case .play: "play.fill"
        case .rhythm: "repeat"
        }
    }
}

extension PlanCard {
    var title: LocalizedStringResource {
        switch self {
        case .workouts: "Workouts"
        case .races: "Races"
        case .goals: "Goals"
        case .gear: "Gear"
        }
    }

    var symbol: String {
        switch self {
        case .workouts: "figure.strengthtraining.traditional"
        case .races: "flag.checkered"
        case .goals: "target"
        case .gear: "shoe.2.fill"
        }
    }
}

/// Opens the editor of a screen's cards.
struct CustomizeButton<Card: ScreenCard>: View {
    var title: LocalizedStringResource
    var layout: CardLayout<Card>
    var identifier: String
    @State private var isEditing = false

    var body: some View {
        Button {
            isEditing = true
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: "slider.horizontal.3")
            }
        }
        .buttonStyle(.borderless)
        .help("Choose what is shown, and in what order")
        .accessibilityIdentifier(identifier == "overview" ? "customize" : "customize-\(identifier)")
        .sheet(isPresented: $isEditing) { CardEditor(title: title, layout: layout, identifier: identifier) }
    }
}
