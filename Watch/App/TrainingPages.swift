import Charts
import KulvarModel
import KulvarStats
import SwiftUI

struct WeekPage: View {
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        let summary = WeekSummary(activities: digest.activities, now: now)
        let lanes = summary.lanes.sorted { $0.comparison.current.duration > $1.comparison.current.duration }.prefix(3)
        let longest = lanes.map { max($0.comparison.current.duration, $0.comparison.previous.duration) }.max() ?? 0
        PageFrame("This week", color: Theme.brand) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Format.hours(summary.comparison.current.duration)).font(.figure(28)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                if let change = summary.comparison.change(.duration) {
                    Text(Format.percent(change)).font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary)
                        .accessibilityLabel("\(Format.percent(change)) vs last week")
                }
            }
            WeekDays(activities: digest.activities, week: summary.week, now: now)
                .frame(minHeight: 34, maxHeight: .infinity).padding(.vertical, 6)
            VStack(spacing: 3) {
                ForEach(lanes) { lane in
                    HStack(spacing: 7) {
                        Image(systemName: lane.sport.symbol).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.color(lane.sport)).frame(width: 18)
                        LaneBar(
                            share: lane.comparison.current.duration / max(longest * 1.05, 1),
                            mark: lane.comparison.previous.duration / max(longest * 1.05, 1), color: Theme.color(lane.sport))
                        Text(Format.hours(lane.comparison.current.duration))
                            .font(.caption2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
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

/// The seven days as columns, in the colours of what was done on them.
struct WeekDays: View {
    var activities: [Activity]
    var week: Period
    var now: Date

    var body: some View {
        let days = (0..<7).map { week.start.addingTimeInterval(Double($0) * 86_400) }
        let sessions = days.map { day in activities.filter { $0.localStart >= day && $0.localStart < day.addingTimeInterval(86_400) } }
        let longest = max(sessions.map { $0.reduce(0) { $0 + $1.duration } }.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(days.indices, id: \.self) { index in
                let isToday = Calendar.training.isDate(days[index], inSameDayAs: now)
                VStack(spacing: 2) {
                    GeometryReader { geometry in
                        VStack(spacing: 1) {
                            Spacer(minLength: 0)
                            if sessions[index].isEmpty { Capsule().fill(Theme.groove).frame(height: 4) }
                            ForEach(sessions[index]) { activity in
                                RoundedRectangle(cornerRadius: 2).fill(Theme.color(activity.sport))
                                    .frame(height: max(activity.duration / longest * (geometry.size.height - 4), 4))
                            }
                        }
                    }
                    Text(days[index].formatted(Date.FormatStyle(timeZone: .gmt).weekday(.narrow)))
                        .font(.system(size: 10, weight: isToday ? .bold : .regular))
                        .foregroundStyle(isToday ? Theme.text : Theme.secondary)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The last session, for the moment it is over and saved.
struct LatestPage: View {
    var activity: Activity
    var now: Date

    var body: some View {
        let color = Theme.color(activity.sport)
        PageFrame("Last session", color: color) {
            HStack(spacing: 7) {
                Image(systemName: activity.sport.symbol).foregroundStyle(color)
                Text(activity.sport.title)
                Spacer(minLength: 2)
                Text(day).foregroundStyle(Theme.secondary)
            }
            .font(.footnote.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Text(activity.distance > 0 ? Format.distance(activity) : Format.hours(activity.duration))
                .font(.figure(36)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 4)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                GridRow {
                    if activity.distance > 0 { figure("Time", Format.hours(activity.duration)) }
                    if let effort { figure(activity.sport == .ride ? "Speed" : "Pace", effort) }
                }
                GridRow {
                    if let rate = activity.averageHeartRate { figure("Heart rate", Format.whole(rate)) }
                    if activity.elevationGain >= 1 { figure("Climb", Format.metres(activity.elevationGain)) }
                }
            }
        }
    }

    private var effort: String? {
        let time = activity.movingDuration ?? activity.duration
        let speed = activity.averageSpeed ?? (time > 0 && activity.distance > 0 ? activity.distance / time : nil)
        return Format.effort(speed, sport: activity.sport)
    }

    private var day: String {
        let calendar = Calendar.training
        let ago = calendar.dateComponents([.day], from: calendar.startOfDay(for: activity.localStart), to: calendar.startOfDay(for: now)).day ?? 0
        return switch ago {
        case ...0: String(localized: "Today")
        case 1: String(localized: "Yesterday")
        default: activity.localStart.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated))
        }
    }

    private func figure(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2).foregroundStyle(Theme.secondary)
            Text(value).font(.footnote.weight(.bold)).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Form with the way it came, and where a rest would lead.
struct FormPage: View {
    var digest: TrainingDigest
    var day: Fitness.Day
    var now: Date

    var body: some View {
        let state = Fitness.state(day)
        PageFrame("Form", color: Theme.speed) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Format.signed(day.form)).font(.figure(36))
                Text(state.advice).font(.footnote.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
            }
            if let history = digest.formHistory, history.count > 6 {
                line(history).frame(minHeight: 30, maxHeight: .infinity).padding(.vertical, 4)
            } else {
                Spacer(minLength: 4)
            }
            HStack {
                level("Fitness", day.fitness, Theme.speed)
                level("Fatigue", day.fatigue, Theme.heart)
            }
            if let rested = digest.form(afterRest: 2, now: now) {
                Text("After 2 days of rest: \(Format.signed(rested.form))").font(.caption2).foregroundStyle(Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.top, 3)
            }
        }
    }

    private func line(_ history: [Double]) -> some View {
        let days = Array(history.enumerated())
        return Chart {
            RuleMark(y: .value("Form", 0)).foregroundStyle(Theme.secondary.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            ForEach(days, id: \.offset) { day in
                LineMark(x: .value("Day", day.offset), y: .value("Form", day.element))
                    .foregroundStyle(Theme.speed).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let last = days.last {
                PointMark(x: .value("Day", last.offset), y: .value("Form", last.element)).foregroundStyle(Theme.text).symbolSize(30)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: 0...(days.count))
        .accessibilityHidden(true)
    }

    private func level(_ title: LocalizedStringKey, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(color).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption2).foregroundStyle(Theme.secondary)
                Text(Format.whole(value)).font(.headline.weight(.bold)).monospacedDigit()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
