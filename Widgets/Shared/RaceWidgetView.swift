import Charts
import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

struct RaceWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let race = digest.races.upcoming(now: now).first {
            let days = race.daysLeft(now: now)
            switch family {
            #if !os(macOS)
                case .accessoryInline: Text("\(race.title), \(race.countdown(now: now))")
                #if os(watchOS)
                    case .accessoryCorner:
                        Text(Format.whole(Double(days))).font(.figure(22)).widgetCurvesContent().widgetLabel(race.title)
                #endif
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: "flag.checkered").font(.system(size: 11, weight: .semibold))
                            Text(Format.whole(Double(days))).font(.figure(19)).minimumScaleFactor(0.5).widgetAccentable()
                        }
                        .padding(4)
                    }
                    .accessibilityElement()
                    .accessibilityLabel(Text("\(race.title), \(race.countdown(now: now))"))
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 0) {
                        Text(race.title).font(.headline).lineLimit(1)
                        Text(race.countdown(now: now)).font(.figure(20)).minimumScaleFactor(0.6).widgetAccentable()
                        Text(Format.dayWithoutYear(race.day)).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
            #endif
            default:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: race.sport.symbol).foregroundStyle(Theme.color(race.sport)).widgetAccentable()
                        Text("Next race").foregroundStyle(Theme.secondary)
                    }
                    .font(.caption.weight(.semibold))
                    Text(days > 1 ? Format.whole(Double(days)) : race.countdown(now: now))
                        .font(.figure(days > 1 ? 44 : 26)).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                    if days > 1 { Text("days to go").font(.caption).foregroundStyle(Theme.secondary) }
                    Spacer(minLength: 0)
                    Text(race.title).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                    Text(Format.dayWithoutYear(race.day)).font(.caption).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else if family.isOnLockScreen {
            Image(systemName: "flag.checkered")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                WidgetTitle("Next race")
                Text("Add a race in Kulvar and it shows up here.").font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
