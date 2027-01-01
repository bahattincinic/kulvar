import KulvarModel
import KulvarStats
import SwiftUI

/// All races: first what is waiting to be arranged, over all of them, then the races themselves.
struct RacesView: View {
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide
    @State private var edited: Race?
    @State private var shown = Shown.upcoming
    /// Ticked on this visit, and so still shown.
    @State private var ticked: Set<UUID> = []

    private enum Shown: CaseIterable { case upcoming, past, all }

    var body: some View {
        let now = Calendar.trainingNow()
        let upcoming = personal.races.all.upcoming(now: now)
        let past = personal.races.all.past(now: now)
        let tasks = personal.races.all.openTasks(now: now, keeping: ticked)
        Page(title: "Races") {
            if personal.races.all.isEmpty {
                ContentUnavailableView {
                    Label("No races yet", systemImage: "flag.checkered")
                } description: {
                    Text("Add the race you are training for and see the days count down.")
                }
                .frame(minHeight: 320)
            } else {
                if !past.isEmpty {
                    Segments(selection: $shown, options: Shown.allCases, identifier: "races-shown") {
                        switch $0 {
                        case .upcoming: "Upcoming"
                        case .past: "Past"
                        case .all: "All"
                        }
                    }
                    .frame(maxWidth: isWide ? 360 : .infinity)
                }
                let waits = shown != .past && !tasks.isEmpty
                if isWide, waits {
                    HStack(alignment: .top, spacing: Theme.spacing) {
                        VStack(spacing: Theme.spacing) { lists(upcoming, past, now: now) }
                        waiting(tasks, now: now)
                    }
                } else {
                    if waits { waiting(tasks, now: now) }
                    lists(upcoming, past, now: now)
                }
            }
        } controls: {
            #if os(iOS)
                if !personal.races.all.isEmpty {
                    PictureButton(title: "Share a picture of the races", identifier: "share-races") {
                        RacePictureSheet(subject: upcoming.isEmpty || shown == .past ? .past : .ahead)
                    }
                }
            #endif
            AddButton(title: "Add race", identifier: "add-race") { edited = .new(for: training.activities, now: now) }
        }
        .sheet(item: $edited) { RaceEditor(race: $0) }
        .modifier(InlineTitle())
        .accessibilityIdentifier("screen-races")
    }

    @ViewBuilder private func lists(_ upcoming: [Race], _ past: [Race], now: Date) -> some View {
        if shown != .past || past.isEmpty { ahead(upcoming, now: now) }
        if shown != .upcoming, !past.isEmpty { over(past) }
    }

    private func waiting(_ tasks: [OpenTask], now: Date) -> some View {
        Card {
            CardHeader("To do", symbol: "checklist", color: Theme.good) {
                Text(tasks.count { !$0.task.isDone }.formatted()).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            VStack(spacing: 0) {
                ForEach(tasks) { item in
                    TaskLine(item: item, now: now) { ticked.insert($0.id) }
                    if item.id != tasks.last?.id { Divider().overlay(Theme.line) }
                }
            }
        }
        .accessibilityRegion("races-waiting")
    }

    private func ahead(_ races: [Race], now: Date) -> some View {
        Card("Ahead", symbol: "flag.checkered") {
            if let next = races.first {
                RaceButton(race: next) { NextRace(race: next, now: now) }
            } else {
                Text("No race ahead.").foregroundStyle(Theme.secondary)
            }
            ForEach(races.dropFirst()) { race in
                Divider().overlay(Theme.line)
                RaceButton(race: race) { RaceRow(race: race, trailing: race.countdown(now: now), showsChecklist: true) }
            }
        }
        .accessibilityRegion("races-ahead")
    }

    private func over(_ races: [Race]) -> some View {
        Card("Past races", symbol: "clock.arrow.circlepath") {
            ForEach(races) { race in
                PastRace(race: race, activities: training.activities)
                if race.id != races.last?.id { Divider().overlay(Theme.line) }
            }
        }
        .accessibilityRegion("races-past")
    }
}
