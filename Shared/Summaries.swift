import KulvarModel
import KulvarStats
import SwiftUI

// What the numbers mean, in words. Shared by the app and its widgets.

/// This week against the same days of last week, as a whole and by sport.
struct WeekSummary {
    let week: Period
    /// Still running, so last week is cut to the same days.
    let isCurrent: Bool
    let comparison: TrainingStats.Comparison
    let lanes: [Lane]

    struct Lane: Identifiable {
        var sport: Sport
        var comparison: TrainingStats.Comparison
        var id: Sport { sport }
    }

    init(activities: [Activity], week: Period? = nil, now: Date) {
        let week = week ?? Period(.week, containing: now)
        let last = week.shifted(by: -1)
        let recent = activities.filter { $0.localStart >= last.start && $0.localStart < week.interval.end }
        self.week = week
        isCurrent = week.contains(now)
        comparison = TrainingStats.compare(recent, week, with: last, now: now)
        lanes = Sport.allCases.compactMap { sport in
            let comparison = TrainingStats.compare(recent.filter { $0.sport == sport }, week, with: last, now: now)
            return comparison.current.count + comparison.previous.count > 0
                ? Lane(sport: sport, comparison: comparison) : nil
        }
    }

    /// The sport that took the most time.
    var leader: Sport? {
        lanes.max { $0.comparison.current.duration < $1.comparison.current.duration }?.sport
    }

    var sentence: String {
        guard let change = comparison.change(.duration) else {
            return String(localized: "Nothing by this day last week, so everything counts.")
        }
        switch change {
        case 0.05...: return String(localized: "\(Format.share(change)) more than by this day last week")
        case ...(-0.05): return String(localized: "\(Format.share(change)) less than by this day last week")
        default: return String(localized: "Right where you were by this day last week")
        }
    }
}

extension Fitness.State {
    var sentence: String {
        switch self {
        case .overreaching: String(localized: "Far more load than you are used to. Rest is what turns it into fitness.")
        case .building: String(localized: "Tired in a useful way. This is where fitness is built.")
        case .steady: String(localized: "In balance. You are keeping what you have.")
        case .fresh: String(localized: "Rested and ready for a hard day or a race.")
        case .detraining: String(localized: "Very rested. Fitness fades if this goes on.")
        }
    }

    /// The same in a few words, for small places.
    var advice: String {
        switch self {
        case .overreaching: String(localized: "Time to rest")
        case .building: String(localized: "Building fitness")
        case .steady: String(localized: "In balance")
        case .fresh: String(localized: "Ready to go hard")
        case .detraining: String(localized: "Fitness is fading")
        }
    }
}

extension Race.Kind {
    var title: LocalizedStringResource {
        switch self {
        case .fiveK: "5K"
        case .tenK: "10K"
        case .halfMarathon: "Half marathon"
        case .marathon: "Marathon"
        case .ultra: "Ultramarathon"
        case .trailRun: "Trail run"
        case .otherRun: "Other run"
        case .roadRace: "Road race"
        case .granFondo: "Gran fondo"
        case .timeTrial: "Time trial"
        case .gravel: "Gravel"
        case .mountainBike: "Mountain bike"
        case .otherRide: "Other ride"
        case .sprintTriathlon: "Sprint triathlon"
        case .olympicTriathlon: "Olympic triathlon"
        case .halfTriathlon: "Half-distance triathlon"
        case .fullTriathlon: "Full-distance triathlon"
        case .duathlon: "Duathlon"
        case .aquathlon: "Aquathlon"
        case .otherMultisport: "Other multisport"
        case .openWater: "Open water swim"
        case .poolSwim: "Pool swim"
        case .other: "Other"
        }
    }
}

extension Race {
    /// "47 days", "Tomorrow" or "Today".
    func countdown(now: Date) -> String {
        switch daysLeft(now: now) {
        case ...0: String(localized: "Today")
        case 1: String(localized: "Tomorrow")
        case let days: String(localized: "\(days) days")
        }
    }
}

extension Goal {
    var color: Color { sport.map(Theme.color) ?? Theme.brand }
    var sportTitle: String { String(localized: sport?.title ?? "All sports") }

    func title(in period: Period) -> String { "\(sportTitle) · \(period.title)" }

    func sentence(_ progress: GoalProgress) -> String {
        if progress.isReached { return String(localized: "Reached") }
        let amount = metric.format(abs(progress.lead))
        if amount == metric.format(0) { return String(localized: "Right on pace") }
        return progress.lead > 0
            ? String(localized: "\(amount) ahead of an even pace")
            : String(localized: "\(amount) behind an even pace")
    }
}

/// Says in words how one period stands against another.
enum Compared {
    static func sentence(_ comparison: TrainingStats.Comparison, metric: Metric, with other: Period) -> String {
        let difference = comparison.current[metric] - comparison.previous[metric]
        let amount = metric.format(abs(difference))
        guard comparison.previous[metric] > 0 else { return String(localized: "Nothing to compare with in \(other.shortTitle)") }
        if amount == metric.format(0) { return String(localized: "Level with \(other.shortTitle)") }
        return difference > 0
            ? String(localized: "\(amount) ahead of \(other.shortTitle)")
            : String(localized: "\(amount) behind \(other.shortTitle)")
    }
}
