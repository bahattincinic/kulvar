import KulvarModel
import SwiftUI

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
