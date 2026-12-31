import KulvarModel
import SwiftUI

/// The surface every block of content sits on.
struct Card<Content: View>: View {
    var title: LocalizedStringResource?
    var subtitle: String?
    var symbol: String?
    @ViewBuilder var content: Content
    @Environment(\.fillsRow) private var fillsRow

    init(
        _ title: LocalizedStringResource? = nil, subtitle: String? = nil, symbol: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                CardHeader(title, symbol: symbol) {
                    if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(Theme.secondary) }
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: fillsRow ? .infinity : nil, alignment: .topLeading)
        .cardSurface()
    }
}

/// A card's name with what belongs beside it.
struct CardHeader<Trailing: View>: View {
    var title: LocalizedStringResource
    var symbol: String?
    var color: Color
    @ViewBuilder var trailing: Trailing

    init(
        _ title: LocalizedStringResource, symbol: String? = nil, color: Color = Theme.accent,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            if let symbol { IconCircle(symbol: symbol, color: color) }
            Text(title).font(.system(.title3, weight: .semibold)).tracking(-0.3).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
    }
}

struct IconCircle: View {
    var symbol: String
    var color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 36, height: 36)
            .background(color.opacity(0.13), in: .circle)
            .accessibilityHidden(true)
    }
}

/// A number with its units set small: "4h 49m", "29.1 km".
struct FigureText: View {
    var text: String
    var size: CGFloat

    init(_ text: String, size: CGFloat) {
        self.text = text
        self.size = size
    }

    var body: some View {
        Text(styled).lineLimit(1)
    }

    private var styled: AttributedString {
        var result = AttributedString()
        for character in text {
            var part = AttributedString(String(character))
            // The space before a unit belongs to it.
            let isUnit = character.isLetter || character.isWhitespace || character == "/"
            part.font = .system(size: isUnit ? size * 0.52 : size, weight: isUnit ? .medium : .bold)
            part.tracking = isUnit ? 0 : -size * 0.03
            result += part
        }
        return result
    }
}

/// The finding a screen opens with: one large figure and a sentence that says what it means.
struct Headline: View {
    var figure: String
    var sentence: String
    var size: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FigureText(figure, size: size)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(sentence)
                .font(.callout)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Side by side where there is room, one under the other on a phone.
struct Columns<Main: View, Side: View>: View {
    var sideWidth: CGFloat = 340
    @ViewBuilder var main: Main
    @ViewBuilder var side: Side
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        if isWide {
            HStack(alignment: .top, spacing: Theme.spacing) {
                VStack(spacing: Theme.spacing) { main }.frame(maxWidth: .infinity)
                VStack(spacing: Theme.spacing) { side }.frame(width: sideWidth)
            }
        } else {
            main
            side
        }
    }
}

/// A number with its name, and how it moved.
struct StatTile: View {
    var title: LocalizedStringResource
    var value: String
    var change: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline).foregroundStyle(Theme.secondary)
            FigureText(value, size: 21).minimumScaleFactor(0.6)
            if let change { ChangeLabel(change: change) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// An arrow and a percentage. More training is not better or worse, so it carries no judging colour.
struct ChangeLabel: View {
    var change: Double

    var body: some View {
        Label(
            Format.percent(change),
            systemImage: change > 0.005 ? "arrow.up.right" : change < -0.005 ? "arrow.down.right" : "equal"
        )
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Theme.secondary)
        .labelStyle(TightLabelStyle())
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

/// One row of sport chips; nil means every sport.
struct SportFilter<Leading: View>: View {
    @Binding var selection: Sport?
    var sports: [Sport]
    /// Another choice at the start of the same row.
    @ViewBuilder var leading: Leading

    init(selection: Binding<Sport?>, sports: [Sport], @ViewBuilder leading: () -> Leading = { EmptyView() }) {
        _selection = selection
        self.sports = sports
        self.leading = leading()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                leading
                chip(nil, title: "All sports")
                ForEach(sports) { chip($0, title: $0.title) }
            }
        }
        .scrollClipDisabled()
    }

    private func chip(_ sport: Sport?, title: LocalizedStringResource) -> some View {
        let isSelected = selection == sport
        return FilterChip(title: title, isSelected: isSelected) { selection = sport } icon: {
            if let sport { Circle().fill(Theme.color(sport)).frame(width: 8, height: 8) }
        }
        .accessibilityIdentifier("sport-\(sport?.rawValue ?? "all")")
    }
}

/// One choice in a row of filters.
struct FilterChip<Icon: View>: View {
    var title: LocalizedStringResource
    var isSelected: Bool
    var action: () -> Void
    @ViewBuilder var icon: Icon

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                icon
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Theme.background : Theme.text)
            .background(isSelected ? Theme.text : Theme.card, in: .capsule)
            .overlay { if !isSelected { Capsule().strokeBorder(Theme.line) } }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension FilterChip where Icon == EmptyView {
    init(title: LocalizedStringResource, isSelected: Bool, action: @escaping () -> Void) {
        self.init(title: title, isSelected: isSelected, action: action) { EmptyView() }
    }
}

/// What a chart shows for the hovered or touched position. The value leads, its name follows.
struct ChartReadout: View {
    struct Row: Identifiable {
        var id: String { name }
        var name: String
        var value: String
        var color: Color?
    }

    var title: String
    var rows: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Theme.secondary)
            ForEach(rows) { row in
                HStack(spacing: 6) {
                    if let color = row.color { Capsule().fill(color).frame(width: 10, height: 3) }
                    Text(row.value).font(.callout.weight(.semibold)).monospacedDigit()
                    Text(row.name).font(.caption).foregroundStyle(Theme.secondary)
                }
            }
        }
        .padding(10)
        .fixedSize()
        .background(Theme.raised, in: .rect(cornerRadius: 10))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .allowsHitTesting(false)
    }
}

/// A scrolling page with the app's margins, capped so lines stay readable on wide windows.
struct Page<Content: View, Controls: View>: View {
    var title: LocalizedStringResource
    @ViewBuilder var controls: Controls
    @ViewBuilder var content: Content
    @Environment(\.report) private var report
    @Environment(\.reports) private var reports
    @Environment(\.isWideLayout) private var isWide

    init(
        title: LocalizedStringResource, @ViewBuilder content: () -> Content,
        @ViewBuilder controls: () -> Controls = { EmptyView() }
    ) {
        self.title = title
        self.content = content()
        self.controls = controls()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                HStack(spacing: 10) {
                    // A report is one page of the analysis, and says so.
                    Text(report == nil ? title : "Analysis")
                        .font(.system(isWide ? .largeTitle : .title, weight: .bold))
                        .tracking(-1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    // Dates lose their meaning when they are cut short. A title only gets smaller.
                    controls.layoutPriority(1)
                    #if os(iOS)
                        if report != nil { RecapButton() }
                    #endif
                }
                .frame(minHeight: 40)
                if let report {
                    Segments(selection: report, options: reports, identifier: "report") { $0.title }
                        .frame(maxWidth: isWide ? CGFloat(reports.count) * 154 : .infinity)
                }
                content
            }
            .padding(.horizontal, isWide ? 28 : Theme.spacing)
            .padding(.top, isWide ? 22 : 4)
            .padding(.bottom, 28)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        .navigationTitle(Text(title))
    }
}

/// A few choices next to each other. The chosen one lies on top.
struct Segments<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [Value]
    var identifier: String
    /// Shown in place of the titles where room is short. They are still read aloud.
    var symbol: ((Value) -> String)?
    var title: (Value) -> LocalizedStringResource

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { selection = option } label: {
                    Group {
                        if let symbol {
                            Image(systemName: symbol(option)).accessibilityLabel(Text(title(option)))
                        } else {
                            Text(title(option)).lineLimit(1).minimumScaleFactor(0.75)
                        }
                    }
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                    .padding(.horizontal, options.count > 3 ? 4 : 12)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .foregroundStyle(isSelected ? Theme.text : Theme.secondary)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8).fill(Theme.segment)
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.raised, in: .rect(cornerRadius: 11))
        .accessibilityRegion(identifier)
    }
}

/// A range of days between two arrows that step through time.
struct DatePill: View {
    var title: String
    /// Nil where stepping makes no sense; an arrow without a target is disabled.
    var step: ((Int) -> Void)?
    var canGoForward = false
    var identifier: String
    var action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let step { arrow("Previous", "chevron.left") { step(-1) } }
            Button(action: action) {
                HStack(spacing: 7) {
                    Image(systemName: "calendar").imageScale(.medium)
                    Text(title).lineLimit(1).minimumScaleFactor(0.75)
                }
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, step == nil ? 14 : 4)
                .frame(minHeight: 36)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
            if let step { arrow("Next", "chevron.right") { step(1) }.disabled(!canGoForward) }
        }
        .background(Theme.card, in: .rect(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line) }
    }

    private func arrow(_ title: LocalizedStringResource, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { Image(systemName: symbol).font(.footnote.weight(.semibold)) }
                .labelStyle(.iconOnly)
                .frame(width: 34, height: 36)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(identifier)-\(symbol == "chevron.left" ? "previous" : "next")")
    }
}

/// Two blocks side by side, equally tall. The first is `ratio` times as wide as the second.
struct Pair: Layout {
    var ratio: CGFloat = 1.44
    var spacing: CGFloat = Theme.spacing

    private func widths(_ width: CGFloat) -> [CGFloat] {
        let second = (width - spacing) / (ratio + 1)
        return [width - spacing - second, second]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 900
        let heights = zip(subviews, widths(width)).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, width) in zip(subviews, widths(bounds.width)) {
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: .init(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

extension View {
    /// The round surface of a button that floats over content: glass where the system has it.
    @ViewBuilder func floatingCircle() -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(.regular.interactive(), in: .circle)
        } else {
            background(.regularMaterial, in: .circle)
        }
    }

    func cardSurface() -> some View {
        background(Theme.card, in: .rect(cornerRadius: Theme.corner))
            .overlay { RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.line).allowsHitTesting(false) }
    }

    /// Names a block without passing the name on to the controls inside it.
    func accessibilityRegion(_ identifier: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(identifier)
    }
}

extension EnvironmentValues {
    /// Set inside a `Pair`: cards stretch to the height of their neighbour.
    @Entry var fillsRow = false
    /// The chosen report, while a page is shown as part of the analysis.
    @Entry var report: Binding<Destination>?
    /// Those there are to choose from.
    @Entry var reports = Destination.reports
    /// Room for two columns, or for seven session cards side by side.
    var isWideLayout: Bool {
        #if os(macOS)
            true
        #else
            horizontalSizeClass == .regular
        #endif
    }
}
