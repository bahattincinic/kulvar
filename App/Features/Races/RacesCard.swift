import KulvarModel
import KulvarStats
import SwiftUI

/// The next race as a countdown, the ones after it as rows, and what became of those that are over.
struct RacesCard: View {
    var activities: [Activity]
    var now: Date
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Race?

    var body: some View {
        let upcoming = personal.races.all.upcoming(now: now)
        let past = personal.races.all.past(now: now)
        Card {
            CardHeader("Races", symbol: "flag.checkered", color: Theme.speed) {
                Button("Add race", systemImage: "plus") {
                    edited = .new(for: activities, now: now)
                }
                .accessibilityIdentifier("add-race")
            }
            if let next = upcoming.first {
                RaceButton(race: next) { NextRace(race: next, now: now) }
            } else {
                Text("Add the race you are training for and see the days count down.").foregroundStyle(Theme.secondary)
            }
            ForEach(upcoming.dropFirst()) { race in
                Divider().overlay(Theme.line)
                RaceButton(race: race) { RaceRow(race: race, trailing: race.countdown(now: now)) }
            }
            if !past.isEmpty {
                DisclosureGroup {
                    VStack(spacing: 10) {
                        ForEach(past) { race in
                            PastRace(race: race, activities: activities)
                        }
                    }
                    .padding(.top, 10)
                } label: {
                    Text("Past races").foregroundStyle(Theme.secondary).accessibilityIdentifier("past-races")
                }
            }
        }
        .sheet(item: $edited) { RaceEditor(race: $0) }
        .accessibilityRegion("races-card")
    }
}

extension Race {
    /// A race to fill in, a month from now, of the first type in the sport done most.
    static func new(for activities: [Activity], now: Date) -> Race {
        let sport = Dictionary(grouping: activities.prefix(100), by: \.sport).max { $0.value.count < $1.value.count }?.key
        return Race(
            title: "", on: now.addingTimeInterval(30 * 86_400), kind: Kind.allCases.first { $0.sport == sport } ?? .fiveK)
    }
}

/// Whatever stands for a race leads to its page.
struct RaceButton<Label: View>: View {
    var race: Race
    @ViewBuilder var label: Label

    var body: some View {
        NavigationLink(value: RaceLink(id: race.id)) { label.contentShape(.rect) }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("race")
    }
}

/// A race that is over, with the time it was recorded in.
struct PastRace: View {
    var race: Race
    var activities: [Activity]

    var body: some View {
        HStack(spacing: 12) {
            RaceButton(race: race) { RaceRow(race: race) }
            if let result = race.result(in: activities) {
                NavigationLink(value: result) {
                    Label(Format.clock(result.duration), systemImage: "chevron.right")
                        .labelStyle(TrailingIconLabelStyle())
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("race-result")
            }
        }
    }
}

struct NextRace: View {
    var race: Race
    var now: Date

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 28) { parts(spread: true) }
            VStack(alignment: .leading, spacing: 14) { parts(spread: false) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func parts(spread: Bool) -> some View {
        let days = race.daysLeft(now: now)
        Group {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(days > 1 ? Format.whole(Double(days)) : race.countdown(now: now))
                    .font(.figure(days > 1 ? 52 : 34)).lineLimit(1).minimumScaleFactor(0.6)
                if days > 1 { Text("days to go").foregroundStyle(Theme.secondary) }
            }
            .padding(.leading, 14)
            .overlay(alignment: .leading) { Capsule().fill(Theme.color(race.sport)).frame(width: 4) }
            VStack(alignment: .leading, spacing: 4) {
                Label(race.title, systemImage: race.sport.symbol).font(.title3.weight(.semibold))
                Text("\(String(localized: race.kind.title)) · \(Format.day(race.day))").foregroundStyle(Theme.secondary)
                if !race.note.isEmpty { Text(race.note).foregroundStyle(Theme.secondary) }
            }
            if spread { Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(race.goals, id: \.self) { Label($0, systemImage: "target") }
            }
            .font(.callout.weight(.medium))
            if !race.tasks.isEmpty { ChecklistCount(tasks: race.tasks).font(.callout) }
        }
    }
}

/// "2 of 5 ready", in green once everything is.
struct ChecklistCount: View {
    var tasks: [Race.Task]

    var body: some View {
        let done = tasks.count(where: \.isDone)
        Label("\(done) of \(tasks.count) ready", systemImage: done == tasks.count ? "checkmark.circle.fill" : "checklist")
            .foregroundStyle(done == tasks.count ? Theme.good : Theme.secondary)
            .fixedSize()
    }
}

struct RaceRow: View {
    var race: Race
    var trailing: String?
    /// Whether to say how much of the checklist is done.
    var showsChecklist = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: race.sport.symbol).foregroundStyle(Theme.color(race.sport)).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(race.title).fontWeight(.medium)
                Text("\(String(localized: race.kind.title)) · \(Format.day(race.day))")
                    .font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.75)
                if showsChecklist, !race.tasks.isEmpty { ChecklistCount(tasks: race.tasks).font(.caption) }
            }
            Spacer(minLength: 8)
            if let trailing { Text(trailing).fontWeight(.semibold).monospacedDigit() }
        }
    }
}

struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.title
            configuration.icon.font(.caption).foregroundStyle(Theme.secondary)
        }
    }
}
