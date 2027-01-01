import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

/// What lies behind the plan. The two libraries are reached from the workouts.
enum PlanPage: Hashable { case races, goals, weight, gear, workouts, drills, exercises }

/// What the training is for, in short: the next race with what it still needs, and how the goals stand.
struct PlanView: View {
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        let now = Calendar.trainingNow()
        Page(title: "Plan") {
            ForEach(personal.plan.rows(paired: isWide), id: \.self) { row in
                if row.count == 2 {
                    Pair(ratio: 1) { ForEach(row) { card($0, now: now) } }.environment(\.fillsRow, true)
                } else {
                    card(row[0], now: now)
                }
            }
            if !isWide || personal.plan.cards.isEmpty { customize.frame(maxWidth: .infinity).padding(.vertical, 8) }
        } controls: {
            if isWide { customize.labelStyle(.iconOnly).foregroundStyle(Theme.secondary) }
        }
        .accessibilityIdentifier("screen-plan")
    }

    private var customize: some View {
        CustomizeButton(title: "Customize plan", layout: personal.plan, identifier: "plan")
    }

    @ViewBuilder private func card(_ card: PlanCard, now: Date) -> some View {
        switch card {
        case .workouts: WorkoutsSummary()
        case .races: RacesSummary(now: now)
        case .goals: GoalsSummary(now: now)
        case .gear: GearSummary()
        }
    }
}

/// The workouts changed last, ready to play.
private struct WorkoutsSummary: View {
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide
    @State private var edited: Workout?
    @State private var played: Workout?

    var body: some View {
        let shown = Array(personal.workouts.all.prefix(isWide ? 4 : 3))
        Card {
            PlanHeader(
                title: "Workouts", symbol: "figure.strengthtraining.traditional", color: Theme.color(.strength), page: .workouts,
                identifier: "plan-workouts")
            if shown.isEmpty {
                Text("Put a session together, then play it at the gym or at the pool.").foregroundStyle(Theme.secondary)
                NewWorkoutMenu { edited = $0 }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 28), count: isWide ? 2 : 1), spacing: 6) {
                    ForEach(shown) { workout in WorkoutLine(workout: workout) { played = workout } }
                }
            }
        }
        .modifier(EditorCover(workout: $edited))
        .modifier(PlayerCover(workout: $played))
        .accessibilityRegion("workouts-card")
    }
}

/// A workout to open, with a button that plays it.
struct WorkoutLine: View {
    var workout: Workout
    var play: () -> Void
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: WorkoutLink(id: workout.id)) {
                HStack(spacing: 12) {
                    Image(systemName: workout.symbol).foregroundStyle(Theme.color(workout.sport)).frame(width: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(workout.title).fontWeight(.medium).lineLimit(1)
                        Text(workout.summary(for: personal.workouts.athlete)).font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if workout.canPlay {
                Button(action: play) {
                    Label("Play", systemImage: "play.fill").labelStyle(.iconOnly).foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44).background(Theme.accent.opacity(0.13), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("play-summary")
            } else {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary).frame(width: 44)
            }
        }
        .frame(minHeight: 50)
    }
}

private struct RacesSummary: View {
    var now: Date
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Race?

    var body: some View {
        let upcoming = personal.races.all.upcoming(now: now)
        let tasks = personal.races.all.openTasks(now: now)
        Card {
            PlanHeader(title: "Races", symbol: "flag.checkered", color: Theme.speed, page: .races, identifier: "plan-races")
            if let next = upcoming.first {
                RaceButton(race: next) { RaceGlance(race: next, now: now) }
                if !tasks.isEmpty {
                    Divider().overlay(Theme.line)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Up next").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                        ForEach(tasks.prefix(1)) { TaskLine(item: $0, now: now) }
                        if tasks.count > 1 {
                            NavigationLink(value: PlanPage.races) {
                                Text("All open tasks: \(tasks.count)").font(.subheadline.weight(.medium))
                                    .foregroundStyle(Theme.accent).frame(minHeight: 36).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("all-tasks")
                        }
                    }
                }
            } else {
                Text("Add the race you are training for and see the days count down.").foregroundStyle(Theme.secondary)
                Button("Add race") { edited = .new(for: training.activities, now: now) }
                    .buttonStyle(.bordered).accessibilityIdentifier("add-first-race")
            }
        }
        .sheet(item: $edited) { RaceEditor(race: $0) }
        .accessibilityRegion("races-card")
    }
}

/// The days left beside the race they lead to.
private struct RaceGlance: View {
    var race: Race
    var now: Date

    var body: some View {
        let days = race.daysLeft(now: now)
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(days > 1 ? Format.whole(Double(days)) : race.countdown(now: now))
                    .font(.figure(days > 1 ? 44 : 24)).lineLimit(1)
                if days > 1 { Text("days to go").font(.caption).foregroundStyle(Theme.secondary) }
            }
            .fixedSize()
            .padding(.leading, 14)
            .overlay(alignment: .leading) { Capsule().fill(Theme.color(race.sport)).frame(width: 4) }
            VStack(alignment: .leading, spacing: 4) {
                Text(race.title).font(.headline).lineLimit(2)
                Text("\(String(localized: race.kind.title)) · \(Format.day(race.day))")
                    .font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.75)
                if !race.tasks.isEmpty { ChecklistCount(tasks: race.tasks).font(.subheadline) }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct GoalsSummary: View {
    var now: Date
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Goal?

    var body: some View {
        let goals = personal.goals.all.map { (goal: $0, progress: GoalProgress($0, activities: training.activities, now: now)) }
        Card {
            PlanHeader(title: "Goals", symbol: "target", color: Theme.accent, page: .goals, identifier: "plan-goals")
            if goals.isEmpty {
                Text("Set an amount for the week, month or year, and see whether you are on pace.").foregroundStyle(Theme.secondary)
                Button("Add goal") { edited = Goal(granularity: .year, metric: .distance, target: 0) }
                    .buttonStyle(.bordered).accessibilityIdentifier("add-first-goal")
            } else {
                NavigationLink(value: PlanPage.goals) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("\(goals.count { $0.progress.isOnPace }) of \(goals.count) on pace").font(.title3.weight(.semibold))
                        ForEach(goals, id: \.goal.id) { goal, progress in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(goal.title(in: progress.period)).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(Format.portion(progress.share)).fontWeight(.semibold).monospacedDigit()
                                }
                                .font(.subheadline)
                                GoalBar(goal: goal, progress: progress)
                                Text(goal.sentence(progress)).font(.caption).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if personal.body.showsWeight {
                Divider().overlay(Theme.line)
                WeightLane(now: now)
            }
        }
        .sheet(item: $edited) { GoalEditor(goal: $0) }
        .accessibilityRegion("goals-card")
    }
}

/// A summary's name, which leads to everything behind it.
struct PlanHeader: View {
    var title: LocalizedStringResource
    var symbol: String
    var color: Color
    var page: PlanPage
    var identifier: String

    var body: some View {
        NavigationLink(value: page) {
            CardHeader(title, symbol: symbol, color: color) {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

struct AddButton: View {
    var title: LocalizedStringResource
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: "plus")
            }
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier(identifier)
    }
}

/// The page names itself in large letters, so the bar needs no title of its own.
struct InlineTitle: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
            content.navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } }
        #else
            content
        #endif
    }
}
