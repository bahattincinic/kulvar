import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

/// Training days of each week as columns of seven places.
struct WeekColumns: View {
    var weeks: [TrainingRhythm.Week]

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(weeks) { week in
                GeometryReader { geometry in
                    ZStack(alignment: .bottom) {
                        Capsule().fill(Theme.groove)
                        if week.days > 0 {
                            Capsule().fill(Theme.brand)
                                .frame(height: max(Double(week.days) / 7 * geometry.size.height, geometry.size.width))
                                .widgetAccentable()
                        }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension TrainingDigest {
    var latest: Activity? { activities.max { $0.localStart < $1.localStart } }
}
