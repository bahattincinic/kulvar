import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// One week's numbers over the course of twelve. Choosing a week on the line puts its numbers at the top.
struct ProgressCard: View {
    var activities: [Activity]
    /// The week the overview shows, which the line ends with.
    var week: Period
    var now: Date
    @Environment(AppRouter.self) private var router
    @Environment(\.fillsRow) private var fillsRow
    /// The raw value of a sport, or empty for all.
    @AppStorage("progressSport") private var storedSport = ""
    @State private var chosen: Date?

    private struct Point: Identifiable {
        var period: Period
        var totals: Totals
        var id: Date { period.start }
    }

    var body: some View {
        let sports = Sport.present(in: activities)
        let sport = Sport(rawValue: storedSport).flatMap { sports.contains($0) ? $0 : nil }
        let points = points(sport)
        let shown = points.first { $0.period.start == chosen } ?? points[points.count - 1]
        // Sports differ too much in distance to be added up, and some have none.
        let hasDistance = sport != nil && points.contains { $0.totals.distance > 0 }
        let metric = hasDistance ? Metric.distance : .duration
        let color = sport.map { Theme.color($0) } ?? Theme.brand
        Card {
            HStack {
                Text(title(shown.period)).font(.system(.title3, weight: .semibold)).tracking(-0.3).lineLimit(1)
                    .minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                sportMenu(sport, sports)
            }
            HStack(alignment: .top) {
                ForEach(hasDistance ? [.distance, .duration, .elevation] : [Metric.duration, .count]) { metric in
                    StatTile(title: metric.title, value: metric.format(shown.totals[metric]))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("progress-figures")
            Text(week.contains(now) ? "Last 12 weeks" : "12 weeks up to this one").font(.caption).foregroundStyle(Theme.secondary)
            chart(points, shown: shown, metric: metric, color: color)
                .frame(minHeight: 180, idealHeight: 190, maxHeight: fillsRow ? .infinity : 200)
            Button {
                router.screen = .volume
            } label: {
                Text("More in the analysis").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 40)
                    .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1.5) }
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("progress-more")
        }
        .onChange(of: week) { chosen = nil }
        .accessibilityRegion("progress-card")
    }

    private func points(_ sport: Sport?) -> [Point] {
        let volume = TrainingStats.volume(sport == nil ? activities : activities.filter { $0.sport == sport }, by: .week, last: 12, now: week.start)
        return volume.periods.map { period in
            Point(period: period, totals: volume.buckets.filter { $0.period == period }.reduce(into: Totals()) { $0.merge($1.totals) })
        }
    }

    private func title(_ period: Period) -> String {
        let current = Period(.week, containing: now)
        if period == current { return String(localized: "This week") }
        if period == current.shifted(by: -1) { return String(localized: "Last week") }
        return period.compactTitle(now: now)
    }

    private func sportMenu(_ sport: Sport?, _ sports: [Sport]) -> some View {
        Menu {
            Picker("Sport", selection: $storedSport) {
                Label("All sports", systemImage: "square.stack.3d.up").tag("")
                ForEach(sports) { sport in
                    Label {
                        Text(sport.title)
                    } icon: {
                        Image(systemName: sport.symbol)
                    }.tag(sport.rawValue)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: sport?.symbol ?? "square.stack.3d.up").foregroundStyle(sport.map { Theme.color($0) } ?? Theme.accent)
                Text(sport?.title ?? "All sports").lineLimit(1)
                Image(systemName: "chevron.down").imageScale(.small).foregroundStyle(Theme.secondary)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.text)
            .frame(minHeight: 36)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityIdentifier("progress-sport")
    }

    private func chart(_ points: [Point], shown: Point, metric: Metric, color: Color) -> some View {
        let value = { (point: Point) in point.totals[metric] / metric.axisDivisor }
        let cursor = Binding<Date?> {
            nil
        } set: { date in
            if let date {
                chosen = points.min { abs($0.id.timeIntervalSince(date)) < abs($1.id.timeIntervalSince(date)) }?.id
            } else {
                #if os(macOS)
                    // The pointer has left. A finger's choice stays, so that it can be read.
                    chosen = nil
                #endif
            }
        }
        return Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Week", point.id), y: .value("Amount", value(point)))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.42), color.opacity(0.03)], startPoint: .top, endPoint: .bottom))
            }
            ForEach(points) { point in
                LineMark(x: .value("Week", point.id), y: .value("Amount", value(point)))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            RuleMark(x: .value("Week", shown.id)).foregroundStyle(Theme.text).lineStyle(StrokeStyle(lineWidth: 2))
            ForEach(points) { point in
                PointMark(x: .value("Week", point.id), y: .value("Amount", value(point)))
                    .symbol {
                        let isShown = point.id == shown.id
                        Circle().fill(isShown ? color : Theme.card)
                            .overlay { Circle().strokeBorder(color, lineWidth: 2.5) }
                            .frame(width: 11, height: 11)
                            .background { if isShown { Circle().fill(color.opacity(0.3)).frame(width: 26, height: 26) } }
                    }
                    .accessibilityLabel(point.period.title)
                    .accessibilityValue(metric.format(point.totals[metric]))
            }
        }
        .chartXScale(domain: points[0].id...points[points.count - 1].id, range: .plotDimension(padding: 13))
        .chartYScale(domain: .automatic(includesZero: true))
        .chartXAxis {
            AxisMarks(values: monthStarts(points)) { mark in
                AxisValueLabel(anchor: .top) {
                    if let date = mark.as(Date.self) {
                        Text(date.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated)))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { mark in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel {
                    if let number = mark.as(Double.self) {
                        Text(metric == .distance ? "\(number.formatted()) km" : String(localized: "\(number.formatted()) h", comment: "Hours on an axis"))
                    }
                }
            }
        }
        .chartCursor(cursor, takesTaps: true)
        .accessibilityRegion("progress-chart")
    }

    /// The first week of each month, except where its name would be cut off at the edge.
    private func monthStarts(_ points: [Point]) -> [Date] {
        let month = { (date: Date) in Calendar.training.component(.month, from: date) }
        return zip(points, points.dropFirst()).filter { month($0.id) != month($1.id) }.map(\.1.id)
    }
}
