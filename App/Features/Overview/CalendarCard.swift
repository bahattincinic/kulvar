import KulvarModel
import KulvarStats
import SwiftUI

/// A year of days, darker to brighter by time trained.
struct CalendarCard: View {
    private let weeks: [[Date]]
    private let durations: [Date: Double]
    private let totals: Totals
    private let today: Date
    @State private var selected: Date?
    @Environment(AppRouter.self) private var router

    private static let gap: CGFloat = 3

    init(activities: [Activity], now: Date) {
        let calendar = Calendar.training
        today = calendar.startOfDay(for: now)
        let first = Period(.week, containing: now).shifted(by: -52).start
        let recent = activities.filter { $0.localStart >= first }
        durations = TrainingStats.dailyDuration(recent)
        totals = Totals(recent)
        weeks = (0..<53).map { week in
            (0..<7).map { calendar.date(byAdding: .day, value: week * 7 + $0, to: first)! }
        }
    }

    var body: some View {
        Card("Last 12 months", subtitle: "\(Format.hours(totals.duration)) · \(Format.kilometres(totals.distance))") {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    months
                    HStack(spacing: Self.gap) {
                        ForEach(weeks, id: \.first) { week in
                            VStack(spacing: Self.gap) { ForEach(week, id: \.self) { cell($0) } }
                        }
                    }
                }
                .frame(minWidth: 53 * (10 + Self.gap))
                .containerRelativeFrame(.horizontal) { width, _ in max(width, 53 * (10 + Self.gap)) }
            }
            .defaultScrollAnchor(.trailing)
            footer
        }
        .accessibilityRegion("calendar-card")
    }

    /// Month names over the week each month starts in.
    private var months: some View {
        HStack(spacing: Self.gap) {
            ForEach(weeks, id: \.first) { week in
                Color.clear
                    .frame(maxWidth: .infinity, minHeight: 14, maxHeight: 14)
                    .overlay(alignment: .leading) {
                        if let first = week.first(where: { Calendar.training.component(.day, from: $0) == 1 }),
                            week.first != weeks.last?.first
                        {
                            Text(first.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated)))
                                .font(.caption2)
                                .foregroundStyle(Theme.secondary)
                                .fixedSize()
                        }
                    }
            }
        }
        .accessibilityHidden(true)
    }

    private func cell(_ day: Date) -> some View {
        let duration = durations[day] ?? 0
        return RoundedRectangle(cornerRadius: 3)
            .fill(day > today ? .clear : Theme.intensity[level(duration)])
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if selected == day { RoundedRectangle(cornerRadius: 3).stroke(Theme.text, lineWidth: 1.5) }
            }
            .onHover { inside in
                if inside, day <= today { selected = day } else if selected == day { selected = nil }
            }
            .onTapGesture { choose(day) }
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("training-day")
            .accessibilityLabel(Text(Format.day(day)))
            .accessibilityValue(Text(Format.hours(duration)))
            .accessibilityHidden(day > today || duration == 0)
    }

    /// A click opens the day. A finger is wider than a day, so a tap only marks it and the line below opens it.
    private func choose(_ day: Date) {
        #if os(macOS)
            if durations[day] != nil { open(day) }
        #else
            selected = day <= today ? day : nil
        #endif
    }

    private func open(_ day: Date) {
        router.showActivities(ActivityFilter(dates: ActivityFilter.days(from: day, through: day)))
    }

    private func level(_ seconds: Double) -> Int {
        switch seconds / 60 {
        case ...0: 0
        case ..<45: 1
        case ..<75: 2
        case ..<120: 3
        default: 4
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if let selected {
                let sentence = Text("\(Format.day(selected)): \(Format.hours(durations[selected] ?? 0))")
                #if os(macOS)
                    sentence.foregroundStyle(Theme.text)
                #else
                    if durations[selected] == nil {
                        sentence.foregroundStyle(Theme.text)
                    } else {
                        Button {
                            open(selected)
                        } label: {
                            HStack(spacing: 4) {
                                sentence.fontWeight(.semibold)
                                Image(systemName: "chevron.right").imageScale(.small)
                            }
                            .padding(.vertical, 10)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("open-day")
                    }
                #endif
            }
            Spacer()
            Text("Rest")
            ForEach(Theme.intensity.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2).fill(Theme.intensity[index]).frame(width: 10, height: 10)
            }
            Text("2h+")
        }
        .font(.caption)
        .foregroundStyle(Theme.secondary)
        .frame(height: 16)
    }
}
