import Charts
import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

struct GoalsWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let goal = digest.goals.first {
            let progress = progress(goal)
            switch family {
            #if !os(macOS)
                case .accessoryCircular:
                    Gauge(value: min(progress.share, 1)) {
                        Image(systemName: goal.sport?.symbol ?? "flag.fill")
                    } currentValueLabel: {
                        Text(Format.portion(progress.share)).minimumScaleFactor(0.5)
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .widgetAccentable()
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 3) {
                        Text(goal.sportTitle).font(.headline)
                        Text("\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))")
                            .font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
                        ProgressView(value: min(progress.share, 1)).widgetAccentable()
                    }
            #endif
            case _ where family.isMedium:
                VStack(alignment: .leading, spacing: 0) {
                    WidgetTitle("Goals")
                    Spacer(minLength: 4)
                    VStack(spacing: 9) {
                        ForEach(digest.goals.prefix(3)) { row($0) }
                    }
                    Spacer(minLength: 0)
                    Age(digest: digest, now: now)
                }
            default:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: goal.sport?.symbol ?? "flag.fill")
                        Text(goal.granularity.title)
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                    Text(Format.portion(progress.share)).font(.figure(34)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))")
                        .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Age(digest: digest, now: now)
                    Spacer(minLength: 0)
                    bar(goal, progress)
                    Text(goal.sentence(progress))
                        .font(.caption2).foregroundStyle(Theme.secondary).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else if family.isOnLockScreen {
            Image(systemName: "flag.fill")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                WidgetTitle("Goals")
                Text("Set a goal in Kulvar and it shows up here.").font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func progress(_ goal: Goal) -> GoalProgress { GoalProgress(goal, activities: digest.activities, now: now) }

    private func bar(_ goal: Goal, _ progress: GoalProgress) -> some View {
        LaneBar(
            share: progress.share, mark: progress.isReached ? nil : progress.expected / max(goal.target, 1), color: goal.color)
    }

    private func row(_ goal: Goal) -> some View {
        let progress = progress(goal)
        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: goal.sport?.symbol ?? "flag.fill").font(.system(size: 11, weight: .semibold)).frame(width: 15)
                Text("\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))").fontWeight(.semibold)
                Text(goal.granularity.title).foregroundStyle(Theme.secondary)
                Spacer(minLength: 4)
                Text(Format.portion(progress.share)).fontWeight(.bold).monospacedDigit()
            }
            .font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            bar(goal, progress)
        }
        .accessibilityElement(children: .combine)
    }
}
