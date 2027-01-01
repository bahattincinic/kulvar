import KulvarModel
import KulvarStats
import SwiftUI

struct GearEditor: View {
    @State private var gear: Gear
    @State private var startDistance: Double?
    @State private var limit: Double?
    /// The sports it is the default of, and since when.
    @State private var defaults: [Sport: Date] = [:]
    @State private var asksToDelete = false
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.dismiss) private var dismiss
    /// Called with new gear once it is saved.
    var onAdd: (Gear) -> Void = { _ in }

    init(gear: Gear, onAdd: @escaping (Gear) -> Void = { _ in }) {
        _gear = State(initialValue: gear)
        _startDistance = State(initialValue: gear.startDistance > 0 ? gear.startDistance / 1000 : nil)
        _limit = State(initialValue: gear.limit.map { $0 / 1000 })
        self.onAdd = onAdd
    }

    private var isNew: Bool { personal.journal.journal[gear.id] == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $gear.kind) { ForEach(Gear.Kind.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    field("Brand", text: $gear.brand, identifier: "gear-brand")
                    field("Model", text: $gear.model, identifier: "gear-model")
                    field("Nickname (optional)", text: $gear.name, identifier: "gear-name")
                }
                if !gear.isRetired { defaultSection }
                Section {
                    distance("Distance before Kulvar", value: $startDistance, identifier: "gear-start")
                    distance("Replace after", value: $limit, identifier: "gear-limit")
                    TextField("Description", text: $gear.note, axis: .vertical).lineLimit(1...4)
                } footer: {
                    Text("Both distances are optional.")
                }
                if !isNew {
                    Button("Delete gear", role: .destructive) { asksToDelete = true }
                        .accessibilityIdentifier("delete-gear")
                        .confirmationDialog("Delete this gear?", isPresented: $asksToDelete, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) {
                                personal.journal.change { $0.remove(gear.id) }
                                dismiss()
                            }
                        } message: {
                            Text("Its activities stay, but no longer say what they were done with. To keep that, retire it instead.")
                        }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New gear" : "Edit gear")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(trimmed.title.isEmpty).accessibilityIdentifier("save-gear")
                }
            }
        }
        .onAppear {
            let journal = personal.journal.journal
            for sport in journal.sports(of: gear.id) { defaults[sport] = journal.latest(sport)?.from }
        }
        #if os(macOS)
            .frame(width: 460, height: 560)
        #endif
    }

    private var defaultSection: some View {
        Section {
            ForEach(sports) { sport in
                let isOn = Binding {
                    defaults[sport] != nil
                } set: {
                    defaults[sport] = $0 ? Calendar.training.startOfDay(for: Calendar.trainingNow()) : nil
                }
                Toggle(isOn: isOn) {
                    Label {
                        Text(sport.title)
                    } icon: {
                        Image(systemName: sport.symbol).foregroundStyle(Theme.color(sport))
                    }
                }
                .accessibilityIdentifier("default-\(sport.rawValue)")
                if let day = defaults[sport] {
                    DatePicker(
                        "Since",
                        selection: Binding {
                            day
                        } set: {
                            defaults[sport] = $0
                        }, in: ...Calendar.trainingNow(),
                        displayedComponents: .date
                    )
                    // Like every local time in Kulvar, days are kept in UTC.
                    .environment(\.timeZone, .gmt)
                    .accessibilityIdentifier("since-\(sport.rawValue)")
                }
            }
        } header: {
            Text("Use by default for")
        } footer: {
            Text("Every activity from that day on counts for this gear, unless you choose other gear for it.")
        }
    }

    /// What this kind is for, and whatever it is already the default of.
    private var sports: [Sport] {
        let present = Sport.present(in: training.activities)
        let usual = gear.kind == .other ? present : gear.kind.sports.filter { $0 == gear.kind.sports.first || present.contains($0) }
        return Sport.allCases.filter { usual.contains($0) || defaults[$0] != nil }
    }

    private func field(_ title: LocalizedStringKey, text: Binding<String>, identifier: String) -> some View {
        TextField(title, text: text).autocorrectionDisabled().accessibilityIdentifier(identifier)
    }

    private func distance(_ title: LocalizedStringResource, value: Binding<Double?>, identifier: String) -> some View {
        LabeledContent {
            HStack {
                TextField(String(localized: title), value: value, format: .number)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                        .keyboardType(.decimalPad)
                    #endif
                    .accessibilityIdentifier(identifier)
                Text(verbatim: "km").foregroundStyle(Theme.secondary)
            }
        } label: {
            Text(title)
        }
    }

    private var trimmed: Gear {
        var gear = gear
        for path in [\Gear.name, \.brand, \.model, \.note] {
            gear[keyPath: path] = gear[keyPath: path].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        gear.startDistance = max(startDistance ?? 0, 0) * 1000
        gear.limit = limit.flatMap { $0 > 0 ? $0 * 1000 : nil }
        return gear
    }

    private func save() {
        let (gear, isNew) = (trimmed, isNew)
        personal.journal.change { journal in
            journal.save(gear)
            for sport in journal.sports(of: gear.id) where defaults[sport] == nil {
                journal.setDefault(nil, for: sport, from: Calendar.trainingNow())
            }
            for (sport, day) in defaults {
                let present = journal.latest(sport)
                if present?.gear != gear.id || present?.from != day { journal.setDefault(gear.id, for: sport, from: day) }
            }
        }
        if isNew { onAdd(gear) }
        dismiss()
    }
}
