import KulvarModel
import KulvarStats
import SwiftUI

/// One subject to a page, turned with the crown. There is nothing to press.
struct WatchPages: View {
    var digest: TrainingDigest?
    @State private var page = Page.week

    enum Page: String { case week, form, goals, race }

    var body: some View {
        if let digest, !digest.activities.isEmpty {
            // Days pass while the app stays open on the wrist.
            TimelineView(.everyMinute) { timeline in
                let now = Calendar.trainingNow(timeline.date)
                TabView(selection: $page) {
                    WeekPage(digest: digest, now: now).tag(Page.week)
                    if let day = digest.form(now: now) { FormPage(day: day).tag(Page.form) }
                    if !digest.goals.isEmpty { GoalsPage(digest: digest, now: now).tag(Page.goals) }
                    if let race = digest.races.upcoming(now: now).first { RacePage(race: race, now: now).tag(Page.race) }
                }
                .tabViewStyle(.verticalPage)
            }
            .foregroundStyle(Theme.text)
            .onOpenURL { url in
                switch url.host() {
                case "form": page = .form
                case "plan": page = url.query() == "race" ? .race : .goals
                default: page = .week
                }
            }
            .onAppear {
                if let name = UserDefaults.standard.string(forKey: "page"), let first = Page(rawValue: name) { page = first }
            }
        } else {
            VStack(spacing: 12) {
                KMark().fill(Theme.brand).frame(width: 44, height: 39)
                Text("Open Kulvar on your iPhone to fill this in.")
                    .font(.footnote).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            }
            .padding()
        }
    }
}

private struct WeekPage: View {
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        let summary = WeekSummary(activities: digest.activities, now: now)
        let lanes = summary.lanes.sorted { $0.comparison.current.duration > $1.comparison.current.duration }.prefix(4)
        let longest = lanes.map { max($0.comparison.current.duration, $0.comparison.previous.duration) }.max() ?? 0
        PageFrame("This week", color: Theme.brand) {
            Text(Format.hours(summary.comparison.current.duration)).font(.figure(34)).minimumScaleFactor(0.6)
            if let change = summary.comparison.change(.duration) {
                Text("\(Format.percent(change)) vs last week").font(.caption2).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 4)
            VStack(spacing: 5) {
                ForEach(lanes) { lane in
                    HStack(spacing: 7) {
                        Image(systemName: lane.sport.symbol).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.color(lane.sport)).frame(width: 18)
                        LaneBar(
                            share: lane.comparison.current.duration / max(longest * 1.05, 1),
                            mark: lane.comparison.previous.duration / max(longest * 1.05, 1), color: Theme.color(lane.sport))
                        Text(Format.hours(lane.comparison.current.duration))
                            .font(.caption2.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.7)
                            .frame(width: 52, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(lane.sport.title))
                    .accessibilityValue(Text(verbatim: Format.hours(lane.comparison.current.duration)))
                }
            }
            Age(digest: digest, now: now)
        }
    }
}

private struct FormPage: View {
    var day: Fitness.Day

    var body: some View {
        let state = Fitness.state(day)
        PageFrame("Form", color: Theme.speed) {
            Text(Format.signed(day.form)).font(.figure(46))
            Text(state.advice).font(.headline).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            HStack {
                level("Fitness", day.fitness, Theme.speed)
                level("Fatigue", day.fatigue, Theme.heart)
            }
        }
    }

    private func level(_ title: LocalizedStringKey, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(Theme.secondary)
            HStack(spacing: 5) {
                Capsule().fill(color).frame(width: 3, height: 16)
                Text(Format.whole(value)).font(.title3.weight(.bold)).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct GoalsPage: View {
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        PageFrame("Goals", color: Theme.good) {
            Spacer(minLength: 0)
            VStack(spacing: 14) {
                // A fourth would not fit, and pages do not scroll.
                ForEach(digest.goals.prefix(3)) { goal in
                    let progress = GoalProgress(goal, activities: digest.activities, now: now)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: goal.sport?.symbol ?? "flag.fill").foregroundStyle(goal.color)
                            Text(goal.granularity.title)
                            Spacer(minLength: 2)
                            Text(Format.portion(progress.share)).fontWeight(.bold).monospacedDigit()
                        }
                        .font(.footnote)
                        LaneBar(
                            share: progress.share, mark: progress.isReached ? nil : progress.expected / max(goal.target, 1),
                            color: goal.color)
                        Text("\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))")
                            .font(.caption2).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct RacePage: View {
    var race: Race
    var now: Date

    var body: some View {
        let days = race.daysLeft(now: now)
        PageFrame("Next race", color: Theme.color(race.sport)) {
            Text(days > 1 ? Format.whole(Double(days)) : race.countdown(now: now))
                .font(.figure(days > 1 ? 52 : 32)).lineLimit(1).minimumScaleFactor(0.5)
            if days > 1 { Text("days to go").font(.footnote).foregroundStyle(Theme.secondary) }
            Spacer(minLength: 4)
            Text(race.title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
            Text(Format.dayWithoutYear(race.day)).font(.footnote).foregroundStyle(Theme.secondary)
        }
    }
}

private struct PageFrame<Content: View>: View {
    private var title: LocalizedStringKey
    private var color: Color
    private var content: Content

    init(_ title: LocalizedStringKey, color: Color, @ViewBuilder content: () -> Content) {
        self.title = title
        self.color = color
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Clear of the round corners, and of the dots that count the pages.
                .padding(.leading, 8)
                .padding(.trailing, 14)
                .navigationTitle(Text(title))
                .containerBackground(color.opacity(0.35).gradient, for: .navigation)
        }
        .containerBackground(color.opacity(0.35).gradient, for: .tabView)
    }
}
