import KulvarModel
import SwiftUI

/// The surface every block of content sits on.
struct Card<Content: View>: View {
    var title: LocalizedStringResource?
    var subtitle: String?
    @ViewBuilder var content: Content

    init(_ title: LocalizedStringResource? = nil, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(Theme.secondary) }
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: Theme.corner))
    }
}

/// The finding a screen opens with: one large figure and a sentence that says what it means.
struct Headline: View {
    var figure: String
    var sentence: String
    var size: CGFloat = 52

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(figure)
                .font(.figure(size))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(sentence)
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Side by side where there is room, one under the other on a phone.
struct Columns<Main: View, Side: View>: View {
    var sideWidth: CGFloat = 340
    /// The side comes first.
    var isReversed = false
    @ViewBuilder var main: Main
    @ViewBuilder var side: Side
    @Environment(\.isWideLayout) private var isWide

    var body: some View {
        if isWide {
            HStack(alignment: .top, spacing: Theme.spacing) {
                if isReversed { VStack(spacing: Theme.spacing) { side }.frame(width: sideWidth) }
                VStack(spacing: Theme.spacing) { main }.frame(maxWidth: .infinity)
                if !isReversed { VStack(spacing: Theme.spacing) { side }.frame(width: sideWidth) }
            }
        } else if isReversed {
            side
            main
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
            Text(value).font(.figure(20)).lineLimit(1).minimumScaleFactor(0.6)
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
struct SportFilter: View {
    @Binding var selection: Sport?
    var sports: [Sport]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(nil, title: "All sports")
                ForEach(sports) { chip($0, title: $0.title) }
            }
        }
        .scrollClipDisabled()
    }

    private func chip(_ sport: Sport?, title: LocalizedStringResource) -> some View {
        let isSelected = selection == sport
        return Button {
            selection = sport
        } label: {
            HStack(spacing: 6) {
                if let sport { Circle().fill(Theme.color(sport)).frame(width: 8, height: 8) }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Theme.background : Theme.text)
            .background(isSelected ? Theme.text : Theme.raised, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sport-\(sport?.rawValue ?? "all")")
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
struct Page<Content: View>: View {
    var title: LocalizedStringResource
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                #if os(macOS)
                    Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                #endif
                content
            }
            .padding(Theme.spacing)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        .navigationTitle(Text(title))
    }
}

extension View {
    /// Names a block without passing the name on to the controls inside it.
    func accessibilityRegion(_ identifier: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(identifier)
    }
}

extension EnvironmentValues {
    /// Room for two columns, or for seven session cards side by side.
    var isWideLayout: Bool {
        #if os(macOS)
            true
        #else
            horizontalSizeClass == .regular
        #endif
    }
}
