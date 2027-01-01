import KulvarModel
import KulvarStats
import SwiftUI

/// Weeks in a row, and how full each was.
struct RhythmPage: View {
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        let rhythm = digest.rhythm(now: now)
        PageFrame("Consistency", color: Theme.brand) {
            Text(verbatim: "\(rhythm.streak)").font(.figure(40))
            Text("weeks in a row").font(.footnote).foregroundStyle(Theme.secondary)
            WeekColumns(weeks: rhythm.weeks).frame(minHeight: 36, maxHeight: .infinity).padding(.vertical, 6)
            HStack {
                if let average = rhythm.average { Small("Days a week", average.formatted(.number.precision(.fractionLength(1)))) }
                Small("Longest streak", rhythm.longest.formatted())
            }
        }
    }
}

/// The year in distance, against the same days of the one before.
struct YearPage: View {
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        let year = Period(.year, containing: now)
        let last = year.shifted(by: -1)
        let all = TrainingStats.compare(digest.activities, year, with: last, now: now)
        let sports = Sport.allCases.compactMap { sport -> (sport: Sport, distance: Double)? in
            let distance = TrainingStats.compare(digest.activities.filter { $0.sport == sport }, year, with: last, now: now).current.distance
            return distance > 0 ? (sport, distance) : nil
        }.sorted { $0.distance > $1.distance }.prefix(3)
        PageFrame("This year", color: Theme.good) {
            Text(Format.kilometres(all.current.distance)).font(.figure(32)).lineLimit(1).minimumScaleFactor(0.6)
            if let change = all.change(.distance) {
                Text("\(Format.percent(change)) vs last year").font(.footnote).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 6)
            VStack(spacing: 7) {
                ForEach(sports, id: \.sport) { item in
                    HStack(spacing: 8) {
                        Image(systemName: item.sport.symbol).foregroundStyle(Theme.color(item.sport)).frame(width: 20)
                        Text(item.sport.title)
                        Spacer(minLength: 2)
                        Text(Format.kilometres(item.distance)).fontWeight(.semibold).monospacedDigit()
                    }
                    .font(.footnote)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

struct IntensityPage: View {
    var intensity: Intensity

    var body: some View {
        PageFrame("Easy and hard", color: Theme.heart) {
            Text(Format.share(intensity.easyShare ?? 0)).font(.figure(34))
            Text("easy in the last 4 weeks").font(.footnote).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            VStack(spacing: 7) {
                line("Easy", intensity.easy, 0.4)
                line("Moderate", intensity.moderate, 0.7)
                line("Hard", intensity.hard, 1)
            }
        }
    }

    private func line(_ title: LocalizedStringResource, _ seconds: Double, _ opacity: Double) -> some View {
        HStack(spacing: 6) {
            Text(title).frame(width: 46, alignment: .leading)
            LaneBar(share: seconds / intensity.total, mark: nil, color: Theme.heart.opacity(opacity))
            Text(Format.share(seconds / intensity.total)).fontWeight(.semibold).monospacedDigit().frame(width: 36, alignment: .trailing)
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}

struct RecoveryPage: View {
    var readings: [TrainingDigest.Reading]

    var body: some View {
        PageFrame(.recovery, color: Theme.power) {
            VStack(spacing: 0) {
                ForEach(readings) { reading in
                    HStack(spacing: 8) {
                        Image(systemName: reading.measure.symbol).font(.footnote).foregroundStyle(reading.measure.color).frame(width: 20)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(reading.measure.format(reading.value)).font(.headline.weight(.bold)).monospacedDigit()
                            if let usual = reading.usual {
                                Text("Usually \(reading.measure.format(usual))").font(.caption2).foregroundStyle(Theme.secondary)
                                    .minimumScaleFactor(0.5)
                            }
                        }
                        Spacer(minLength: 2)
                        if let standing = reading.standing, standing != .usual {
                            Image(systemName: standing == .above ? "arrow.up" : "arrow.down").font(.footnote.weight(.bold))
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxHeight: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(reading.measure.title))
                    .accessibilityValue(Text(verbatim: reading.measure.format(reading.value)))
                }
            }
        }
    }
}

struct WeightPage: View {
    var weight: TrainingDigest.Weight

    var body: some View {
        PageFrame(.bodyWeight, color: Theme.power) {
            Text(Format.bodyWeight(weight.current)).font(.figure(36)).lineLimit(1).minimumScaleFactor(0.6)
            Text("7-day average").font(.footnote).foregroundStyle(Theme.secondary)
            Spacer(minLength: 6)
            if let target = weight.target, let share = weight.share {
                LaneBar(share: share, mark: nil, color: Theme.power)
                Text(
                    share >= 1
                        ? "You reached your goal of \(Format.bodyWeight(target))."
                        : "\(Format.bodyWeight(weight.left ?? 0)) to go to \(Format.bodyWeight(target))"
                )
                .font(.footnote).lineLimit(2).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            if let pace = weight.pace { Small("Per week", "\(Format.tenths(pace)) kg") }
        }
    }
}

/// A figure under its name.
struct Small: View {
    private var title: LocalizedStringKey
    private var value: String

    init(_ title: LocalizedStringKey, _ value: String) { (self.title, self.value) = (title, value) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2).foregroundStyle(Theme.secondary)
            Text(value).font(.headline.weight(.bold)).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
