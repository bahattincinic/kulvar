import KulvarModel
import SwiftUI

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
