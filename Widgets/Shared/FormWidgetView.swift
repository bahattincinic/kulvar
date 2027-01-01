import Charts
import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

struct FormWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let day = digest.form(now: now) {
            let state = Fitness.state(day)
            switch family {
            #if !os(macOS)
                case .accessoryInline: Text("Form \(Format.signed(day.form)), \(state.advice)")
                #if os(watchOS)
                    case .accessoryCorner:
                        Text(Format.signed(day.form)).font(.figure(22)).widgetCurvesContent().widgetLabel(state.advice)
                #endif
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: -1) {
                            Text(Format.signed(day.form)).font(.figure(19)).minimumScaleFactor(0.5).widgetAccentable()
                            Text("Form").font(.system(size: 11, weight: .medium))
                        }
                        .padding(4)
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Form").font(.headline)
                        Text(Format.signed(day.form)).font(.figure(20)).widgetAccentable()
                        Text(state.advice).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
            #endif
            default:
                VStack(alignment: .leading, spacing: 2) {
                    WidgetTitle("Form")
                    Text(Format.signed(day.form)).font(.figure(40)).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                    Text(state.advice)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Age(digest: digest, now: now)
                    Spacer(minLength: 0)
                    HStack(spacing: 12) {
                        level("Fitness", day.fitness, Theme.speed)
                        level("Fatigue", day.fatigue, Theme.heart)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private func level(_ title: LocalizedStringKey, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 5) {
                Capsule().fill(color).frame(width: 3, height: 12).widgetAccentable()
                Text(Format.whole(value)).font(.subheadline.weight(.bold)).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
