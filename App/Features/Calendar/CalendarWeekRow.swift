import KulvarModel
import KulvarStats
import SwiftUI

/// A week as seven columns of sessions. On a wide screen each session is a small card and the week's sums
/// stand at the end; on a phone sessions shrink to an icon with a time, and the sums move below.
struct CalendarWeekRow: View {
    var week: CalendarWeek
    var today: Date
    var title: LocalizedStringResource?
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.map { String(localized: $0) } ?? week.period.title).font(.headline)
                Spacer()
                if title != nil {
                    Text(week.period.title).font(.subheadline).foregroundStyle(Theme.secondary)
                }
            }
            HStack(alignment: .top, spacing: isWide ? 8 : 4) {
                ForEach(week.days) { DayColumn(day: $0, today: today) }
                if isWide { WeekSums(week: week).frame(width: 150) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if !isWide { WeekSums(week: week) }
        }
        .accessibilityRegion("calendar-week")
    }
}

private struct DayColumn: View {
    var day: CalendarWeek.Day
    var today: Date
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        let isToday = day.date == today
        VStack(spacing: isWide ? 6 : 4) {
            HStack(spacing: 4) {
                Text(day.date.formatted(style.weekday(isWide ? .abbreviated : .narrow)))
                    .foregroundStyle(Theme.secondary)
                if isWide { Spacer(minLength: 0) }
                Text(day.date.formatted(style.day()))
                    .fontWeight(isToday ? .bold : .regular)
                    .foregroundStyle(isToday ? Theme.accent : Theme.text)
            }
            .font(.caption)
            .monospacedDigit()
            ForEach(personal.races.all.filter { $0.day == day.date }) { race in
                HStack(spacing: 5) {
                    Image(systemName: "flag.checkered")
                    if isWide {
                        Text(race.title).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.background)
                .padding(6)
                .frame(maxWidth: .infinity)
                .background(Theme.text, in: .rect(cornerRadius: 6))
                .accessibilityElement()
                .accessibilityLabel(Text(race.title))
                .accessibilityIdentifier("calendar-race")
            }
            ForEach(day.activities) { activity in
                NavigationLink(value: activity) {
                    if isWide { SessionCard(activity: activity) } else { SessionIcon(activity: activity) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "\(activity.name), \(Format.hours(activity.duration))"))
                .accessibilityIdentifier("calendar-session")
            }
            Spacer(minLength: 0)
        }
        .padding(isWide ? 8 : 4)
        .frame(maxWidth: .infinity, minHeight: isWide ? 104 : 72, maxHeight: .infinity)
        .background(Theme.background.opacity(0.6), in: .rect(cornerRadius: 10))
        .overlay {
            if isToday { RoundedRectangle(cornerRadius: 10).stroke(Theme.accent, lineWidth: 1) }
        }
        .opacity(day.date > today ? 0.5 : 1)
    }

    private var style: Date.FormatStyle { Date.FormatStyle(timeZone: .gmt) }
}

private struct SessionCard: View {
    var activity: Activity

    var body: some View {
        let color = Theme.color(activity.sport)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: activity.sport.symbol).foregroundStyle(color)
                Text(Format.hours(activity.duration)).fontWeight(.semibold)
            }
            .font(.caption)
            if activity.distance > 0 { Text(Format.distance(activity)).font(.caption) }
            Text(activity.name).font(.caption2).foregroundStyle(Theme.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .monospacedDigit()
        .padding(.vertical, 6)
        .padding(.leading, 9)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.14))
        .overlay(alignment: .leading) { color.frame(width: 3) }
        .clipShape(.rect(cornerRadius: 6))
        .contentShape(.rect)
        .help(activity.name)
    }
}

private struct SessionIcon: View {
    var activity: Activity

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: activity.sport.symbol).font(.footnote).foregroundStyle(Theme.color(activity.sport))
            Text(Duration.seconds(activity.duration).formatted(.time(pattern: .hourMinute)))
                .font(.caption2)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(Theme.color(activity.sport).opacity(0.14), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
    }
}

private struct WeekSums: View {
    var week: CalendarWeek
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        if isWide {
            VStack(alignment: .leading, spacing: 6) {
                Text(Format.hours(week.totals.duration)).font(.figure(17)).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(Format.kilometres(week.totals.distance)) · \(Format.metres(week.totals.elevation))")
                    .foregroundStyle(Theme.secondary)
                ForEach(week.sports) { sum($0) }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .monospacedDigit()
            .padding(8)
        } else {
            HStack(spacing: 8) {
                Text(Format.hours(week.totals.duration)).fontWeight(.semibold)
                Text(Format.kilometres(week.totals.distance)).foregroundStyle(Theme.secondary)
                Spacer(minLength: 4)
                Text(Format.metres(week.totals.elevation)).foregroundStyle(Theme.secondary)
            }
            .font(.subheadline)
            .monospacedDigit()
        }
    }

    private func sum(_ item: CalendarWeek.SportTotals) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.color(item.sport)).frame(width: 7, height: 7)
            Text(item.sport.title)
            Spacer(minLength: 2)
            Text(Format.hours(item.totals.duration)).foregroundStyle(Theme.secondary)
        }
    }
}
