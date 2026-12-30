import KulvarModel
import KulvarStats
import SwiftUI

/// Leads to a race's page. The race itself changes while its page is open.
struct RaceLink: Hashable {
    var id: Race.ID
}

/// Everything about one race: how long until then, what is left to arrange, and how the training for it goes.
struct RaceDetailView: View {
    var id: Race.ID
    @Environment(AppModel.self) private var model
    @Environment(\.isWideLayout) private var isWide
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false

    var body: some View {
        let now = Calendar.trainingNow()
        let race = model.races.all.first { $0.id == id }
        ScrollView {
            if let race {
                let isOver = race.daysLeft(now: now) < 0
                VStack(spacing: Theme.spacing) {
                    RaceHero(race: race, now: now)
                    if isWide {
                        HStack(alignment: .top, spacing: Theme.spacing) {
                            ChecklistCard(race: race, now: now)
                            VStack(spacing: Theme.spacing) { side(race, isOver: isOver, now: now) }
                        }
                    } else {
                        if isOver { side(race, isOver: isOver, now: now) }
                        ChecklistCard(race: race, now: now)
                        if !isOver { side(race, isOver: isOver, now: now) }
                    }
                }
                .padding(.horizontal, isWide ? 28 : Theme.spacing)
                .padding(.vertical, isWide ? 22 : 8)
                .frame(maxWidth: 1240)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.background)
        .navigationTitle(Text(verbatim: race?.title ?? ""))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { isEditing = true }.accessibilityIdentifier("edit-race")
            }
        }
        .sheet(isPresented: $isEditing) { if let race { RaceEditor(race: race) } }
        .onChange(of: race == nil, initial: true) { _, isGone in if isGone { dismiss() } }
        .accessibilityIdentifier("screen-race")
    }

    @ViewBuilder private func side(_ race: Race, isOver: Bool, now: Date) -> some View {
        if let result = race.result(in: model.activities) { ResultCard(result: result) }
        if !race.goals.isEmpty {
            Card("Goals", symbol: "target") {
                ForEach(race.goals, id: \.self) { Text($0).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
        if !isOver { BuildUpCard(race: race, activities: model.activities, now: now) }
        if !race.note.isEmpty {
            Card("Description", symbol: "text.alignleft") { Text(race.note).foregroundStyle(Theme.secondary).textSelection(.enabled) }
        }
    }
}

private struct RaceHero: View {
    var race: Race
    var now: Date
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        let days = race.daysLeft(now: now)
        VStack(alignment: .leading, spacing: 6) {
            Label { Text(race.kind.title) } icon: { Image(systemName: race.sport.symbol).foregroundStyle(Theme.color(race.sport)) }
                .font(.subheadline.weight(.semibold))
            Text(race.title).font(.system(isWide ? .largeTitle : .title, weight: .bold)).tracking(-0.8)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Group {
                Label(Format.day(race.day), systemImage: "calendar")
                if !race.place.isEmpty { Label(race.place, systemImage: "mappin.and.ellipse") }
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.8))
            Spacer(minLength: 20)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if days > 1 {
                    Text(Format.whole(Double(days))).font(.figure(isWide ? 72 : 58))
                    Text("days to go").foregroundStyle(.white.opacity(0.8))
                } else if days >= 0 {
                    Text(race.countdown(now: now)).font(.figure(42))
                }
                Spacer(minLength: 0)
            }
        }
        .foregroundStyle(.white)
        .padding(isWide ? 30 : 20)
        .frame(maxWidth: .infinity, minHeight: days < 0 ? 0 : 230, alignment: .topLeading)
        .background { TrackBackground() }
        .clipShape(.rect(cornerRadius: Theme.corner))
        .environment(\.colorScheme, .dark)
        .accessibilityRegion("race-hero")
    }
}

/// The race as it was recorded.
private struct ResultCard: View {
    var result: Activity

    var body: some View {
        NavigationLink(value: result) {
            Card("Result", symbol: "flag.checkered") {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        FigureText(Format.clock(result.duration), size: 32)
                        Text(result.distance > 0 ? "\(Format.distance(result)) · \(result.name)" : result.name)
                            .font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("race-page-result")
    }
}

/// The training in the race's sport over the last weeks. A triathlon counts everything.
private struct BuildUpCard: View {
    var race: Race
    var activities: [Activity]
    var now: Date

    var body: some View {
        let countsAll = race.sport == .multisport || race.sport == .other
        let recent = activities.filter {
            (countsAll || $0.sport == race.sport) && $0.localStart > now.addingTimeInterval(-28 * 86_400) && $0.localStart <= now
        }
        let totals = Totals(recent)
        let metric: Metric = countsAll ? .duration : .distance
        let longest = recent.max { countsAll ? $0.duration < $1.duration : $0.distance < $1.distance }
        Card("The last four weeks", symbol: "chart.bar") {
            if let longest {
                HStack(alignment: .top) {
                    StatTile(title: "Per week", value: metric.format(totals[metric] / 4))
                    StatTile(title: "Sessions", value: Metric.count.format(totals[.count]))
                    StatTile(title: "Longest", value: countsAll ? Format.hours(longest.duration) : Format.distance(longest))
                }
            } else {
                Text("No training in this sport yet.").foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityRegion("race-build-up")
    }
}
