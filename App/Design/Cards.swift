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
