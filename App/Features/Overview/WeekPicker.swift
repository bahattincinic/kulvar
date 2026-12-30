import KulvarStats
import SwiftUI

/// Steps through the weeks, or jumps to one with a calendar.
struct WeekPicker: View {
    @Binding var week: Period
    /// The day of the oldest activity.
    var first: Date
    var now: Date
    @State private var isOpen = false

    var body: some View {
        DatePill(
            title: week.compactTitle(now: now), step: { week = week.shifted(by: $0) }, canGoForward: week.interval.end <= now,
            identifier: "week"
        ) { isOpen = true }
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(spacing: 12) {
                DatePicker("Week", selection: day, in: min(first, now)...now, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    // Activities carry their local time as UTC.
                    .environment(\.timeZone, .gmt)
                    .environment(\.calendar, .training)
                Button("This week") {
                    week = Period(.week, containing: now)
                    isOpen = false
                }
                .disabled(week.contains(now))
            }
            .padding(16)
            .frame(minWidth: 280)
            .presentationDetents([.medium])
        }
    }

    private var day: Binding<Date> {
        Binding {
            week.contains(now) ? now : max(week.start, first)
        } set: { day in
            week = Period(.week, containing: day)
            isOpen = false
        }
    }
}
