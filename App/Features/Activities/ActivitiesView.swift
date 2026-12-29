import KulvarModel
import SwiftUI

struct ActivitiesView: View {
    @Environment(AppModel.self) private var model
    @State private var sport: Sport?
    @State private var search = ""

    var body: some View {
        let months = grouped
        Page(title: "Activities") {
            if model.activities.isEmpty {
                NoActivitiesView()
            } else {
                SportFilter(selection: $sport, sports: Sport.present(in: model.activities))
                if months.isEmpty { ContentUnavailableView.search(text: search) }
                LazyVStack(alignment: .leading, spacing: Theme.spacing) {
                    ForEach(months, id: \.start) { MonthSection(start: $0.start, activities: $0.activities) }
                }
            }
        }
        .searchable(text: $search, prompt: "Name or place")
        .accessibilityIdentifier("screen-activities")
    }

    /// Activities come newest first, so months can be cut in one pass.
    private var grouped: [(start: Date, activities: [Activity])] {
        var months: [(start: Date, activities: [Activity])] = []
        for activity in model.activities where matches(activity) {
            if let last = months.last, activity.localStart >= last.start {
                months[months.count - 1].activities.append(activity)
            } else {
                let start = Calendar.training.dateInterval(of: .month, for: activity.localStart)!.start
                months.append((start, [activity]))
            }
        }
        return months
    }

    private func matches(_ activity: Activity) -> Bool {
        (sport == nil || activity.sport == sport)
            && (search.isEmpty || activity.name.localizedStandardContains(search)
                || activity.locationName?.localizedStandardContains(search) == true)
    }
}

private struct MonthSection: View {
    var start: Date
    var activities: [Activity]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(start.formatted(Date.FormatStyle(timeZone: .gmt).month(.wide).year())).font(.headline)
                Spacer()
                Text(Format.hours(activities.reduce(0) { $0 + $1.duration }))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
            LazyVStack(spacing: 0) {
                ForEach(activities) { activity in
                    NavigationLink(value: activity) { ActivityRow(activity: activity).padding(.horizontal, 16) }
                        .buttonStyle(.plain)
                    if activity.id != activities.last?.id { Divider().overlay(Theme.line).padding(.leading, 60) }
                }
            }
            .background(Theme.card, in: .rect(cornerRadius: Theme.corner))
        }
    }
}

struct ActivityRow: View {
    var activity: Activity

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: activity.sport.symbol)
                .foregroundStyle(Theme.color(activity.sport))
                .frame(width: 30, height: 30)
                .background(Theme.color(activity.sport).opacity(0.14), in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.name.isEmpty ? String(localized: activity.sport.title) : activity.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(Format.day(activity.localStart)).font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(activity.distance > 0 ? Format.distance(activity) : Format.hours(activity.duration))
                    .fontWeight(.semibold)
                if activity.distance > 0 {
                    Text(secondary).font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
        }
        .padding(.vertical, 11)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("activity-row")
    }

    private var secondary: String {
        [Format.hours(activity.duration), Format.effort(activity.averageSpeed, sport: activity.sport)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
