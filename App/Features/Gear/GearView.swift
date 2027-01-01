import KulvarModel
import KulvarStats
import SwiftUI

/// Leads to one piece of gear. It changes while its page is open.
struct GearLink: Hashable {
    var id: Gear.ID
}

/// All gear: what is in use, then what is retired.
struct GearView: View {
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Gear?

    var body: some View {
        let all = personal.journal.journal.use(training.activities).latestFirst
        let (inUse, retired) = (all.filter { !$0.gear.isRetired }, all.filter(\.gear.isRetired))
        Page(title: "Gear") {
            if all.isEmpty {
                ContentUnavailableView {
                    Label("No gear yet", systemImage: "shoe.2.fill")
                } description: {
                    Text("Add your shoes and bikes, and see how far each has taken you.")
                }
                .frame(minHeight: 320)
            }
            if !inUse.isEmpty { list("In use", inUse).accessibilityRegion("gear-in-use") }
            if !retired.isEmpty { list("Retired", retired).accessibilityRegion("gear-retired") }
        } controls: {
            AddButton(title: "Add gear", identifier: "add-gear") { edited = Gear(kind: .shoes) }
        }
        .sheet(item: $edited) { GearEditor(gear: $0) }
        .modifier(InlineTitle())
        .accessibilityIdentifier("screen-gear")
    }

    private func list(_ title: LocalizedStringResource, _ items: [GearUse]) -> some View {
        Card(title) {
            VStack(spacing: 0) {
                ForEach(items, id: \.gear.id) { item in
                    GearRow(use: item)
                    if item.gear.id != items.last?.gear.id { Divider().overlay(Theme.line) }
                }
            }
        }
    }
}

struct GearRow: View {
    var use: GearUse
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        let sports = personal.journal.journal.sports(of: use.gear.id)
        NavigationLink(value: GearLink(id: use.gear.id)) {
            VStack(spacing: 8) {
                HStack(spacing: 13) {
                    IconCircle(symbol: use.gear.kind.symbol, color: use.gear.isRetired ? Theme.secondary : Theme.color(use.gear.kind))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(use.gear.title).fontWeight(.medium)
                        Text(details(sports)).font(.caption).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(Format.kilometres(use.distance)).fontWeight(.semibold).monospacedDigit().layoutPriority(1)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                if !use.gear.isRetired { WearBar(use: use) }
            }
            .padding(.vertical, 11)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("gear")
    }

    private func details(_ sports: [Sport]) -> String {
        if !sports.isEmpty {
            let names = sports.map { String(localized: $0.title) }.formatted(.list(type: .and))
            return String(localized: "Default for \(names)")
        }
        return !use.gear.name.isEmpty && !use.gear.product.isEmpty ? use.gear.product : String(localized: use.gear.kind.title)
    }
}

/// How much of its life gear has behind it. Nothing without a limit.
struct WearBar: View {
    var use: GearUse

    var body: some View {
        if let share = use.share {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.groove)
                    Capsule().fill(share >= 1 ? Theme.accent : Theme.color(use.gear.kind))
                        .frame(width: max(min(share, 1) * geometry.size.width, 6))
                }
            }
            .frame(height: 6)
            .accessibilityElement()
            .accessibilityLabel(Text("\(Format.portion(share)) of its limit"))
        }
    }
}

/// One piece of gear: how far it went, what it is for, and what was done with it.
struct GearDetailView: View {
    var id: Gear.ID
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isWideLayout) private var isWide
    @State private var edited: Gear?
    @State private var asksToRetire = false

    var body: some View {
        let use = personal.journal.journal.use(training.activities).first { $0.gear.id == id }
        ScrollView {
            if let use {
                VStack(spacing: Theme.spacing) {
                    Columns {
                        summary(use)
                    } side: {
                        defaults(use.gear)
                        if !use.gear.note.isEmpty {
                            Card("Description", symbol: "text.alignleft") {
                                Text(use.gear.note).foregroundStyle(Theme.secondary).textSelection(.enabled)
                            }
                        }
                    }
                    activities(use)
                }
                .padding(.horizontal, isWide ? 28 : Theme.spacing)
                .padding(.vertical, isWide ? 22 : 8)
                .frame(maxWidth: 1240)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.background)
        .navigationTitle(Text(verbatim: use?.gear.title ?? ""))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { edited = use?.gear }.accessibilityIdentifier("edit-gear")
            }
        }
        .sheet(item: $edited) { GearEditor(gear: $0) }
        .onChange(of: use == nil, initial: true) { _, isGone in if isGone { dismiss() } }
        .accessibilityIdentifier("screen-gear-detail")
    }

    private func summary(_ use: GearUse) -> some View {
        Card {
            HStack(spacing: 12) {
                IconCircle(symbol: use.gear.kind.symbol, color: Theme.color(use.gear.kind))
                VStack(alignment: .leading, spacing: 2) {
                    Text(use.gear.title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    if !use.gear.name.isEmpty, !use.gear.product.isEmpty {
                        Text(use.gear.product).font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                }
                Spacer(minLength: 0)
                if use.gear.isRetired {
                    Text("Retired").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Theme.raised, in: .capsule)
                }
            }
            Headline(figure: Format.kilometres(use.distance), sentence: sentence(use))
            WearBar(use: use)
            HStack(alignment: .top) {
                StatTile(title: "Sessions", value: Metric.count.format(use.totals[.count]))
                StatTile(title: "Time", value: Metric.duration.format(use.totals[.duration]))
                StatTile(title: "Climb", value: Metric.elevation.format(use.totals[.elevation]))
            }
        }
        .accessibilityRegion("gear-summary")
    }

    private func sentence(_ use: GearUse) -> String {
        guard let limit = use.gear.limit, limit > 0 else {
            return use.gear.startDistance > 0
                ? String(localized: "\(Format.kilometres(use.gear.startDistance)) of it before Kulvar")
                : String(localized: "with this so far")
        }
        let left = limit - use.distance
        return left > 0
            ? String(localized: "\(Format.kilometres(left)) left until \(Format.kilometres(limit))")
            : String(localized: "\(Format.kilometres(-left)) past its limit of \(Format.kilometres(limit))")
    }

    private func defaults(_ gear: Gear) -> some View {
        let journal = personal.journal.journal
        let sports = journal.sports(of: gear.id)
        return Card("Default", symbol: "checkmark.circle") {
            ForEach(sports) { sport in
                if let since = journal.latest(sport)?.from {
                    LabeledContent {
                        Text("since \(Format.shortDay(since))").foregroundStyle(Theme.secondary)
                    } label: {
                        Label {
                            Text(sport.title)
                        } icon: {
                            Image(systemName: sport.symbol).foregroundStyle(Theme.color(sport))
                        }
                    }
                }
            }
            if gear.isRetired {
                Text("It is retired. What was done with it stays.").font(.subheadline).foregroundStyle(Theme.secondary)
                Button("Use again") {
                    var gear = gear
                    gear.isRetired = false
                    personal.journal.change { $0.save(gear) }
                }
                .buttonStyle(.bordered).accessibilityIdentifier("unretire-gear")
            } else {
                if sports.isEmpty {
                    Text("New activities get their gear from the default of their sport.")
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                }
                HStack {
                    if sports.isEmpty {
                        Button("Make default") { edited = gear }.accessibilityIdentifier("make-default")
                    }
                    Button("Retire") { asksToRetire = true }
                        .accessibilityIdentifier("retire-gear")
                        .confirmationDialog("Retire this gear?", isPresented: $asksToRetire, titleVisibility: .visible) {
                            Button("Retire") { personal.journal.change { $0.retire(gear.id, now: Calendar.trainingNow()) } }
                        } message: {
                            Text("It keeps its activities, and new ones no longer get it. You can use it again at any time.")
                        }
                }
                .buttonStyle(.bordered)
            }
        }
        .accessibilityRegion("gear-default")
    }

    @ViewBuilder private func activities(_ use: GearUse) -> some View {
        if use.activities.isEmpty {
            Card("Activities") { Text("Nothing was done with it yet.").foregroundStyle(Theme.secondary) }
        } else {
            Card("Activities", subtitle: use.activities.count > 20 ? String(localized: "the newest 20") : nil) {
                VStack(spacing: 0) {
                    ForEach(use.activities.prefix(20)) { activity in
                        Divider().overlay(Theme.line)
                        NavigationLink(value: activity) { ActivityRow(activity: activity) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

extension [GearUse] {
    /// What was used last comes first, and what was never used before all of it: it was just added.
    var latestFirst: [GearUse] {
        sorted { ($0.activities.first?.start ?? .distantFuture) > ($1.activities.first?.start ?? .distantFuture) }
    }
}

extension Gear.Kind {
    var title: LocalizedStringResource {
        switch self {
        case .shoes: "Shoes"
        case .bike: "Bike"
        case .other: "Other gear"
        }
    }

    var symbol: String {
        switch self {
        case .shoes: "shoe.fill"
        case .bike: "bicycle"
        case .other: "backpack.fill"
        }
    }
}

extension Theme {
    static func color(_ kind: Gear.Kind) -> Color {
        switch kind {
        case .shoes: color(.run)
        case .bike: color(.ride)
        case .other: accent
        }
    }
}
