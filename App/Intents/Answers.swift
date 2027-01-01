import Foundation
import KulvarModel
import KulvarStats

/// What Siri says. Whole sentences that make sense without a screen.
enum Answers {
    /// "6 hours, 12 minutes". Siri reads "6h 12m" letter by letter.
    static func time(_ seconds: Double) -> String {
        let minutes = (seconds / 60).rounded() * 60
        return Duration.seconds(minutes).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }

    static func summary(_ activities: [Activity], of choice: PeriodChoice, sport: Sport?, now: Date) -> String {
        let counted = activities.filter { sport == nil || $0.sport == sport }
        let period = choice.period(now: now)
        let comparison = TrainingStats.compare(counted, period, with: period.shifted(by: -1), now: now)
        var title = String(localized: choice.title)
        if let sport { title += ", \(String(localized: sport.title))" }
        let done = comparison.current
        guard done.count > 0 else { return String(localized: "\(title): no training.") }
        let sessions = String(localized: "\(done.count) sessions")
        let amounts = [sessions, time(done.duration), done.distance > 0 ? Format.kilometres(done.distance) : nil].compactMap(\.self)
        let said = "\(title): \(amounts.joined(separator: ", "))."
        return [said, change(comparison, of: period.granularity)].compactMap(\.self).joined(separator: " ")
    }

    /// Against the period before, without its dates: those are hard to follow by ear. Nil when there was nothing then.
    private static func change(_ comparison: TrainingStats.Comparison, of granularity: Granularity) -> String? {
        guard comparison.previous.duration > 0 else { return nil }
        let difference = ((comparison.current.duration - comparison.previous.duration) / 60).rounded() * 60
        let amount = time(abs(difference))
        return switch (granularity, difference) {
        case (_, 0): String(localized: "As much as the time before.")
        case (.week, 0...): String(localized: "\(amount) more than the week before.")
        case (.week, _): String(localized: "\(amount) less than the week before.")
        case (.month, 0...): String(localized: "\(amount) more than the month before.")
        case (.month, _): String(localized: "\(amount) less than the month before.")
        case (.year, 0...): String(localized: "\(amount) more than the year before.")
        case (.year, _): String(localized: "\(amount) less than the year before.")
        }
    }

    static func last(_ activity: Activity) -> String {
        let amounts = [
            activity.distance > 0 ? Format.distance(activity) : nil, time(activity.duration),
            activity.distance > 0 ? Format.effort(activity.averageSpeed, sport: activity.sport) : nil,
        ].compactMap(\.self)
        return "\(activity.name), \(Format.dayWithoutYear(activity.localStart)): \(amounts.joined(separator: ", "))."
    }

    static func next(_ race: Race, now: Date) -> String {
        let open = race.tasks.count { !$0.isDone }
        let when = "\(race.title): \(race.countdown(now: now)), \(Format.dayWithoutYear(race.day))."
        return open == 0 ? when : when + " " + String(localized: "Still to arrange: \(open).")
    }

    static func goals(_ goals: [Goal], activities: [Activity], now: Date) -> String {
        goals.map { goal in
            let progress = GoalProgress(goal, activities: activities, now: now)
            let amounts = String(localized: "\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))")
            return "\(goal.title(in: progress.period)): \(amounts). \(goal.sentence(progress))."
        }.joined(separator: " ")
    }
}
