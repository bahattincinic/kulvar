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
        .accessibilityIdentifier("calendar-card")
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
            .onTapGesture { selected = day <= today ? day : nil }
            .accessibilityElement()
            .accessibilityLabel(Text(Format.day(day)))
            .accessibilityValue(Text(Format.hours(duration)))
            .accessibilityHidden(day > today || duration == 0)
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
                Text("\(Format.day(selected)): \(Format.hours(durations[selected] ?? 0))")
                    .foregroundStyle(Theme.text)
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
