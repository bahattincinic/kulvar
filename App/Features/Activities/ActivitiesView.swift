import KulvarModel
import KulvarStats
import SwiftUI

struct ActivitiesView: View {
    @Environment(TrainingStore.self) private var training
    @Environment(AppRouter.self) private var router
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide
    @State private var filter = ActivityFilter()
    @State private var showsRacesOnly = false
    @AppStorage("activitiesLayout") private var layout = Layout.list

    enum Layout: String { case list, calendar }

    var body: some View {
        let found = training.activities.filter {
            (!showsRacesOnly || personal.isRace($0, among: training.activities)) && filter.matches($0, note: filter.search.isEmpty ? "" : personal.journal.journal.note($0))
        }
        Page(title: "Activities") {
            if training.activities.isEmpty {
                NoActivitiesView()
            } else {
                HStack(spacing: 10) {
                    SearchField(text: $filter.search).frame(maxWidth: isWide ? 320 : .infinity)
                    Segments(
                        selection: $layout, options: [.list, .calendar], identifier: "activities-layout",
                        symbol: { $0 == .list ? "list.bullet" : "calendar" }
                    ) {
                        $0 == .list ? "List" : "Calendar"
                    }
                    .fixedSize()
                    #if os(macOS)
                        .help("List or calendar")
                    #endif
                    if isWide { Spacer(minLength: 0) }
                }
                SportFilter(selection: $filter.sport, sports: Sport.present(in: training.activities)) {
                    if showsRacesOnly || training.activities.contains(where: { personal.isRace($0, among: training.activities) }) {
                        FilterChip(title: "Races", isSelected: showsRacesOnly) {
                            showsRacesOnly.toggle()
                        } icon: {
                            Image(systemName: "flag.checkered").font(.caption)
                        }
                        .accessibilityIdentifier("races-only")
                    }
                }
                if found.isEmpty {
                    nothingFound
                } else if layout == .list {
                    list(found)
                } else {
                    calendar(found)
                }
            }
        } controls: {
            if !training.activities.isEmpty {
                DateFilter(dates: $filter.dates, first: training.activities.last?.localStart ?? .distantPast)
            }
        }
        .onChange(of: router.filter, initial: true) {
            guard let requested = router.filter else { return }
            filter = requested
            showsRacesOnly = false
            router.filter = nil
        }
        .accessibilityIdentifier("screen-activities")
    }

    @ViewBuilder private var nothingFound: some View {
        if filter.search.isEmpty {
            ContentUnavailableView {
                Label("No activities here", systemImage: "calendar")
            } description: {
                Text("Nothing matches this sport and these dates.")
            } actions: {
                Button("Show all activities") {
                    filter = ActivityFilter()
                    showsRacesOnly = false
                }.accessibilityIdentifier("show-all")
            }
        } else {
            ContentUnavailableView.search(text: filter.search)
        }
    }

    private func list(_ activities: [Activity]) -> some View {
        LazyVStack(alignment: .leading, spacing: Theme.spacing) {
            ForEach(months(activities), id: \.start) { MonthSection(start: $0.start, activities: $0.activities) }
        }
    }

    private func calendar(_ activities: [Activity]) -> some View {
        let now = Calendar.trainingNow()
        // A rest week is worth seeing, but only as long as nothing is searched for.
        let weeks = CalendarWeek.weeks(activities, now: now).filter { week in
            (filter.search.isEmpty || !week.isEmpty)
                && filter.dates.map { week.period.interval.end > $0.start && week.period.start < $0.end } ?? true
        }
        return LazyVStack(spacing: 12) {
            ForEach(weeks) { week in
                Card { CalendarWeekRow(week: week, today: Calendar.training.startOfDay(for: now)) }
            }
        }
    }

    /// Activities come newest first, so months can be cut in one pass.
    private func months(_ activities: [Activity]) -> [(start: Date, activities: [Activity])] {
        var months: [(start: Date, activities: [Activity])] = []
        for activity in activities {
            if let last = months.last, activity.localStart >= last.start {
                months[months.count - 1].activities.append(activity)
            } else {
                let start = Calendar.training.dateInterval(of: .month, for: activity.localStart)!.start
                months.append((start, [activity]))
            }
        }
        return months
    }
}

/// Finds activities by what is written about them.
struct SearchField: View {
    @Binding var text: String
    var prompt: LocalizedStringResource = "Name, place or note"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
            TextField(String(localized: prompt), text: $text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .accessibilityIdentifier("search")
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .frame(minHeight: 38)
        .background(Theme.card, in: .rect(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line) }
    }
}

private struct MonthSection: View {
    var start: Date
    var activities: [Activity]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(start.formatted(Date.FormatStyle(timeZone: .gmt).month(.wide).year()))
                    .font(.system(.title3, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(Format.hours(activities.reduce(0) { $0 + $1.duration }))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.bottom, 12)
            LazyVStack(spacing: 0) {
                ForEach(activities) { activity in
                    Divider().overlay(Theme.line)
                    NavigationLink(value: activity) { ActivityRow(activity: activity) }.buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .cardSurface()
    }
}

struct ActivityRow: View {
    var activity: Activity
    /// Left out where the day is clear from what is around the row.
    var showsDay = true
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        HStack(spacing: 13) {
            IconCircle(symbol: activity.sport.symbol, color: Theme.color(activity.sport))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(activity.name.isEmpty ? String(localized: activity.sport.title) : activity.name).fontWeight(.medium)
                    if personal.isRace(activity, among: training.activities) {
                        Image(systemName: "flag.checkered").font(.caption).foregroundStyle(Theme.speed).accessibilityLabel("Race")
                    }
                    if !personal.journal.journal.note(activity).isEmpty {
                        Image(systemName: "text.bubble").font(.caption).foregroundStyle(Theme.secondary)
                            .accessibilityLabel("Has a note")
                    }
                }
                Text(details).font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.hours(activity.duration)).fontWeight(.semibold)
                if isCrowded, let effort { Text(effort).font(.caption).foregroundStyle(Theme.secondary) }
            }
            .layoutPriority(1)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("activity-row")
    }

    /// A phone has no room for the day and everything else on one line.
    private var isCrowded: Bool { showsDay && !isWide }

    private var effort: String? {
        activity.distance > 0 ? Format.effort(activity.averageSpeed, sport: activity.sport) : nil
    }

    private var details: String {
        [
            showsDay ? Format.dayWithoutYear(activity.localStart) : nil, isCrowded ? nil : Format.time(activity.localStart),
            activity.distance > 0 ? Format.distance(activity) : String(localized: activity.sport.title),
            isCrowded ? nil : effort,
        ].compactMap { $0 }.joined(separator: " · ")
    }
}
