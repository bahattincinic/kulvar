import KulvarModel
import KulvarStats
import SwiftUI

/// The days of a week, and what was done on the chosen one.
struct DailyCard: View {
    var activities: [Activity]
    var week: Period
    var now: Date
    @State private var chosen: Date?
    @Environment(AppRouter.self) private var router
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        let days = CalendarWeek.weeks(activities.filter { week.contains($0.localStart) }, last: 1, now: week.start)[0].days
        let today = Calendar.training.startOfDay(for: now)
        // Today, or in an earlier week the last day something was done.
        let usual = days.first { $0.date == today } ?? days.last { !$0.activities.isEmpty } ?? days[0]
        let day = days.first { $0.date == chosen } ?? usual
        Card {
            CardHeader("Daily") {
                Button {
                    router.showActivities(ActivityFilter())
                } label: {
                    HStack(spacing: 5) {
                        Text("All activities")
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.accent)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("all-activities")
            }
            HStack(spacing: 4) {
                ForEach(days) { item in
                    Button {
                        chosen = item.date
                    } label: {
                        DayTab(day: item, isChosen: item.id == day.id, isAhead: item.date > today)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(item.id == day.id ? .isSelected : [])
                    .accessibilityIdentifier("day")
                }
            }
            VStack(spacing: 0) {
                ForEach(personal.races.all.filter { $0.day == day.date }) { race in
                    Divider().overlay(Theme.line)
                    Label(race.title, systemImage: "flag.checkered")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)
                }
                ForEach(day.activities) { activity in
                    Divider().overlay(Theme.line)
                    NavigationLink(value: activity) { ActivityRow(activity: activity, showsDay: false) }.buttonStyle(.plain)
                }
                if day.activities.isEmpty {
                    Divider().overlay(Theme.line)
                    Text(day.date > today ? "Still to come" : "Rest day")
                        .foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 18)
                }
            }
        }
        .onChange(of: week) { chosen = nil }
        .accessibilityRegion("daily-card")
    }
}

private struct DayTab: View {
    var day: CalendarWeek.Day
    var isChosen: Bool
    var isAhead: Bool

    var body: some View {
        let style = Date.FormatStyle(timeZone: .gmt)
        let sports = Sport.allCases.filter { sport in day.activities.contains { $0.sport == sport } }
        VStack(spacing: 5) {
            Text(day.date.formatted(style.weekday(.abbreviated)))
                .font(.caption)
                .foregroundStyle(isChosen ? Theme.accent : Theme.secondary)
            Text(day.date.formatted(style.day()))
                .font(.callout.weight(.semibold))
                .foregroundStyle(isChosen ? Theme.accent : isAhead ? Theme.secondary : Theme.text)
            HStack(spacing: 3) {
                ForEach(sports) { Circle().fill(Theme.color($0)).frame(width: 5, height: 5) }
            }
            .frame(height: 5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background(Theme.brand.opacity(isChosen ? 0.13 : 0), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Format.day(day.date)))
        .accessibilityValue(Text(Format.hours(day.activities.reduce(0) { $0 + $1.duration })))
    }
}
