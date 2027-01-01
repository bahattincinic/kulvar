import Charts
import KulvarModel
import KulvarStats
import SwiftUI

struct GoalsPage: View {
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

struct RacePage: View {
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
