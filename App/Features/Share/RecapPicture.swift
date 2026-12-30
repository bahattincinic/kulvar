#if os(iOS)
    import KulvarModel
    import KulvarStats
    import SwiftUI

    /// What a recap can show besides its large figure.
    enum RecapBlock: String, CaseIterable, Identifiable {
        case change, figures, chart, sports, longest, records

        var id: String { rawValue }
        var title: LocalizedStringResource {
            switch self {
            case .change: "Comparison"
            case .figures: "More figures"
            case .chart: "Chart"
            case .sports: "Sports"
            case .longest: "Longest activity"
            case .records: "Records"
            }
        }
    }

    enum RecapLook: String, CaseIterable, Identifiable {
        case night, orange, light, photo

        var id: String { rawValue }
        var title: LocalizedStringResource {
            switch self {
            case .night: "Night"
            case .orange: "Orange"
            case .light: "Light"
            case .photo: "Photo"
            }
        }
        /// The ground the picture stands on.
        var color: Color {
            switch self {
            case .night, .photo: Color(hex: 0x18191D)
            case .orange: Color(hex: 0xD63F08)
            case .light: Color(hex: 0xF5F5F2)
            }
        }
    }

    /// The picture of a week, month or year. Whatever is chosen for it fits: the more there is, the smaller it gets.
    struct RecapPicture: View {
        var recap: Recap
        /// Set when only one sport is counted.
        var sport: Sport?
        var metric: Metric
        var blocks: Set<RecapBlock>
        var look: RecapLook
        var format: PictureFormat
        var photo: UIImage?

        private var ink: Color { look == .light ? Color(hex: 0x191A1D) : .white }
        private var faint: Color { ink.opacity(look == .orange ? 0.9 : 0.7) }
        /// Orange on orange would not be seen.
        private var highlight: Color { look == .orange ? .white : Theme.brand }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    KMark().fill(highlight).frame(width: 27, height: 24)
                    Text(verbatim: "Kulvar").font(.system(size: 19, weight: .bold)).tracking(-0.5)
                }
                ViewThatFits(in: .vertical) {
                    content(1)
                    content(0.9)
                    content(0.8)
                    content(0.7)
                    content(0.6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            .foregroundStyle(ink)
            .padding(format.insets)
            .frame(width: format.size.width, height: format.size.height)
            .background { background }
            .clipped()
            .environment(\.colorScheme, look == .light ? .light : .dark)
            // A picture looks the same whatever text size its maker reads.
            .environment(\.dynamicTypeSize, .large)
        }

        /// `u` is the size everything is drawn at.
        private func content(_ u: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 18 * u) {
                VStack(alignment: .leading, spacing: 2 * u) {
                    HStack(spacing: 7 * u) {
                        if let sport { Image(systemName: sport.symbol) }
                        Text(recap.period.compactTitle(now: Calendar.trainingNow()))
                    }
                    .font(.system(size: 19 * u, weight: .semibold))
                    FigureText(metric.format(recap.comparison.current[metric]), size: 66 * u).minimumScaleFactor(0.5)
                    HStack(spacing: 8 * u) {
                        Text(metric.recapTitle).foregroundStyle(faint)
                        if blocks.contains(.change), let change = recap.comparison.change(metric) {
                            Label(
                                Format.share(change),
                                systemImage: change > 0.005 ? "arrow.up.right" : change < -0.005 ? "arrow.down.right" : "equal")
                                .labelStyle(TightLabelStyle()).fontWeight(.semibold)
                            Text(recap.period.granularity.previousTitle).foregroundStyle(faint)
                        }
                    }
                    .font(.system(size: 14 * u))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                if blocks.contains(.figures) { figures(u) }
                if blocks.contains(.chart) { chart(u) }
                if blocks.contains(.sports), sport == nil, !recap.lanes.isEmpty { sports(u) }
                if blocks.contains(.longest), let longest { activity(longest, u) }
                if blocks.contains(.records), !recap.records.isEmpty { records(u) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func figures(_ u: CGFloat) -> some View {
            HStack(alignment: .top, spacing: 14 * u) {
                ForEach(Metric.allCases.filter { $0 != metric && recap.comparison.current[$0] > 0 }) {
                    figure($0.title, $0.format(recap.comparison.current[$0]), u)
                }
                figure("Active days", "\(recap.activeDays)", u)
            }
        }

        private func figure(_ title: LocalizedStringResource, _ value: String, _ u: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 2 * u) {
                FigureText(value, size: 20 * u).minimumScaleFactor(0.6)
                Text(title).font(.system(size: 12 * u)).foregroundStyle(faint).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func chart(_ u: CGFloat) -> some View {
            let values = recap.bars.map { $0[metric] }
            let highest = max(values.max() ?? 0, 1)
            let isLong = values.count > 12
            return HStack(alignment: .bottom, spacing: (isLong ? 2.5 : 6) * u) {
                ForEach(values.indices, id: \.self) { index in
                    VStack(spacing: 5 * u) {
                        UnevenRoundedRectangle(topLeadingRadius: 3 * u, topTrailingRadius: 3 * u)
                            .fill(values[index] > 0 ? highlight : ink.opacity(0.22))
                            .frame(height: max(values[index] / highest * 66 * u, 2.5))
                        // The days of a month are named once a week, wider than their bar.
                        Color.clear.frame(height: 12 * u).overlay {
                            if !isLong || index % 7 == 0 {
                                Text(barTitle(index)).font(.system(size: 10.5 * u)).foregroundStyle(faint).fixedSize()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 83 * u, alignment: .bottom)
        }

        private func barTitle(_ index: Int) -> String {
            let style = Date.FormatStyle(timeZone: .gmt)
            let granularity = recap.period.granularity
            let date = Calendar.training.date(byAdding: granularity == .year ? .month : .day, value: index, to: recap.period.start)!
            return switch granularity {
            case .week: date.formatted(style.weekday(.abbreviated))
            case .month: "\(index + 1)"
            case .year: date.formatted(style.month(.narrow))
            }
        }

        private func sports(_ u: CGFloat) -> some View {
            // Climb and distance say nothing about strength, so time measures the lanes there.
            let measure: Metric = recap.lanes.allSatisfy { $0.totals[metric] > 0 } ? metric : .duration
            let lanes = recap.lanes.sorted { $0.totals[measure] > $1.totals[measure] }.prefix(4)
            let longest = max(lanes.first?.totals[measure] ?? 1, 1)
            return VStack(spacing: 9 * u) {
                ForEach(Array(lanes)) { lane in
                    HStack(spacing: 9 * u) {
                        Image(systemName: lane.sport.symbol).font(.system(size: 14 * u)).frame(width: 20 * u)
                            .foregroundStyle(look == .orange ? .white : Theme.color(lane.sport))
                        GeometryReader { space in
                            Capsule().fill(ink.opacity(0.16)).overlay(alignment: .leading) {
                                Capsule().fill(look == .orange ? .white : Theme.color(lane.sport))
                                    .frame(width: max(space.size.width * lane.totals[measure] / longest, 6 * u))
                            }
                        }
                        .frame(height: 6 * u)
                        Text(measure.format(lane.totals[measure])).font(.system(size: 13 * u, weight: .semibold)).monospacedDigit()
                            .frame(width: 74 * u, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }

        private var longest: Activity? { metric == .distance ? recap.farthest ?? recap.longest : recap.longest }

        private func activity(_ activity: Activity, _ u: CGFloat) -> some View {
            row(
                activity.sport.symbol, activity.name.isEmpty ? String(localized: activity.sport.title) : activity.name,
                "Longest activity",
                metric == .distance && activity.distance > 0 ? Format.distance(activity) : Format.clock(activity.duration), u)
        }

        private func records(_ u: CGFloat) -> some View {
            VStack(spacing: 10 * u) {
                ForEach(recap.records.prefix(format == .story ? 3 : 1)) { record in
                    row("trophy.fill", record.kind.title, "Record", record.kind.format(record.best.value), u)
                }
            }
        }

        private func row(_ symbol: String, _ name: String, _ kind: LocalizedStringResource, _ value: String, _ u: CGFloat) -> some View {
            HStack(spacing: 10 * u) {
                Image(systemName: symbol).font(.system(size: 14 * u)).foregroundStyle(highlight).frame(width: 20 * u)
                VStack(alignment: .leading, spacing: 1 * u) {
                    Text(name).font(.system(size: 14 * u, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(kind).font(.system(size: 11 * u)).foregroundStyle(faint)
                }
                Spacer(minLength: 6)
                FigureText(value, size: 18 * u)
            }
        }

        @ViewBuilder private var background: some View {
            switch look {
            case .photo where photo != nil: PhotoBackground(photo: photo!, size: format.size, middle: 0.42)
            case .night, .photo: NightBackground(size: format.size)
            case .orange: look.color.overlay { LaneLines().stroke(.white.opacity(0.13), lineWidth: 2) }
            case .light: look.color.overlay { LaneLines().stroke(.black.opacity(0.06), lineWidth: 2) }
            }
        }
    }

    /// Lanes that cross the picture at the slant of the mark.
    private struct LaneLines: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                let slant = rect.height * 0.35
                for x in stride(from: -slant, through: rect.width, by: 46) {
                    path.move(to: CGPoint(x: x, y: rect.maxY))
                    path.addLine(to: CGPoint(x: x + slant, y: rect.minY))
                }
            }
        }
    }

    extension Metric {
        /// Under a large figure, where the bare name of the unit reads oddly.
        fileprivate var recapTitle: LocalizedStringResource {
            switch self {
            case .distance: "covered"
            case .duration: "of training"
            case .elevation: "climbed"
            case .count: "sessions"
            }
        }
    }

    extension Granularity {
        fileprivate var previousTitle: LocalizedStringResource {
            switch self {
            case .week: "vs last week"
            case .month: "vs the month before"
            case .year: "vs the year before"
            }
        }
    }
#endif
