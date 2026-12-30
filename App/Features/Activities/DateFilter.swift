import KulvarStats
import SwiftUI

/// The range of days a list is limited to, as a pill that opens the choices.
struct DateFilter: View {
    @Binding var dates: DateInterval?
    /// The day of the oldest activity.
    var first: Date
    @State private var isOpen = false

    private let now = Calendar.trainingNow()

    var body: some View {
        HStack(spacing: 6) {
            if dates != nil {
                Button("All dates", systemImage: "xmark.circle.fill") { dates = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityIdentifier("clear-dates")
            }
            DatePill(
                title: title, step: dates.map { dates in { self.dates = shifted(dates, by: $0) } },
                canGoForward: dates.map { $0.end <= now } ?? false, identifier: "dates"
            ) { isOpen = true }
            .popover(isPresented: $isOpen, arrowEdge: .bottom) { choices.presentationDetents([.medium]) }
        }
    }

    /// The week, month or year before or after. Any other range moves by its own length.
    private func shifted(_ dates: DateInterval, by count: Int) -> DateInterval {
        for granularity in Granularity.allCases {
            let period = Period(granularity, containing: dates.start)
            if period.interval == dates { return period.shifted(by: count).interval }
        }
        return DateInterval(start: dates.start.addingTimeInterval(Double(count) * dates.duration), duration: dates.duration)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 16) {
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Granularity.allCases) { granularity in
                    let current = Period(granularity, containing: now)
                    GridRow {
                        choice(DateRangeTitle.current(granularity), current, "dates-this-\(granularity.rawValue)")
                        choice(DateRangeTitle.last(granularity), current.shifted(by: -1), "dates-last-\(granularity.rawValue)")
                    }
                }
            }
            Divider().overlay(Theme.line)
            VStack(spacing: 10) {
                DatePicker("From", selection: from, in: first...now, displayedComponents: .date)
                    .accessibilityIdentifier("dates-from")
                DatePicker("To", selection: through, in: first...now, displayedComponents: .date)
                    .accessibilityIdentifier("dates-to")
            }
            // Activities carry their local time as UTC.
            .environment(\.timeZone, .gmt)
            HStack {
                Button("All dates") {
                    dates = nil
                    isOpen = false
                }
                .disabled(dates == nil)
                Spacer()
                Button("Done") { isOpen = false }.buttonStyle(.borderedProminent).accessibilityIdentifier("dates-done")
            }
        }
        .padding(18)
        .frame(minWidth: 300)
    }

    private func choice(_ title: LocalizedStringResource, _ period: Period, _ identifier: String) -> some View {
        let isChosen = dates == period.interval
        return Button {
            dates = period.interval
            isOpen = false
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .foregroundStyle(isChosen ? Theme.background : Theme.text)
                .background(isChosen ? Theme.text : Theme.raised, in: .rect(cornerRadius: 10))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var title: String { dates.map { DateRangeTitle.title($0, now: now) } ?? String(localized: "All dates") }

    private var lastDay: Date { min(dates?.end.addingTimeInterval(-86_400) ?? now, now) }

    private var from: Binding<Date> {
        Binding {
            max(dates?.start ?? first, first)
        } set: { day in
            dates = ActivityFilter.days(from: day, through: max(day, lastDay))
        }
    }

    private var through: Binding<Date> {
        Binding {
            max(lastDay, first)
        } set: { day in
            dates = ActivityFilter.days(from: min(day, dates?.start ?? first), through: day)
        }
    }
}

/// Names a range the way a person would: "Last week" before "21–27 Dec 2026".
enum DateRangeTitle {
    static func current(_ granularity: Granularity) -> LocalizedStringResource {
        switch granularity {
        case .week: "This week"
        case .month: "This month"
        case .year: "This year"
        }
    }

    static func last(_ granularity: Granularity) -> LocalizedStringResource {
        switch granularity {
        case .week: "Last week"
        case .month: "Last month"
        case .year: "Last year"
        }
    }

    static func title(_ dates: DateInterval, now: Date) -> String {
        for granularity in Granularity.allCases {
            let period = Period(granularity, containing: now)
            if dates == period.interval { return String(localized: current(granularity)) }
            if dates == period.shifted(by: -1).interval { return String(localized: last(granularity)) }
        }
        let lastDay = dates.end.addingTimeInterval(-86_400)
        if lastDay <= dates.start { return Format.day(dates.start) }
        return (dates.start..<lastDay).formatted(Date.IntervalFormatStyle(timeZone: .gmt).day().month(.abbreviated).year())
    }
}
