import KulvarModel
import KulvarStats
import SwiftUI

/// A choice that takes no more room than its answer: a capsule that opens a menu.
struct MenuPill<Value: Hashable>: View {
    var label: LocalizedStringResource
    @Binding var selection: Value
    var options: [Value]
    var identifier: String
    var title: (Value) -> String

    var body: some View {
        Menu {
            Picker(selection: $selection) {
                ForEach(options, id: \.self) { Text(title($0)).tag($0) }
            } label: {
                Text(label)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Text(title(selection)).lineLimit(1)
                Image(systemName: "chevron.down").imageScale(.small).foregroundStyle(Theme.secondary)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.raised, in: .capsule)
            .contentShape(.capsule)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(title(selection)))
        .accessibilityIdentifier(identifier)
    }
}

/// The four measures with their numbers. The chosen one is what the chart below shows.
struct MetricTabs: View {
    @Binding var selection: Metric
    var value: (Metric) -> String

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(Metric.allCases) { metric in
                let isSelected = metric == selection
                Button {
                    selection = metric
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(metric.title).font(.caption.weight(.medium))
                            .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
                        FigureText(value(metric), size: 19)
                            .foregroundStyle(isSelected ? Theme.text : Theme.secondary)
                            .minimumScaleFactor(0.55)
                        Capsule().fill(isSelected ? Theme.brand : .clear).frame(height: 3).padding(.top, 2)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("metric-\(metric.rawValue)")
            }
        }
        .accessibilityRegion("metric")
    }
}

/// Puts views next to each other and goes on below when the line is full.
struct WrappingRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let (places, height) = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? places.map(\.maxX).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for (subview, place) in zip(subviews, arrange(subviews, width: bounds.width).places) {
            subview.place(
                at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (places: [CGRect], height: CGFloat) {
        var places: [CGRect] = []
        var (x, y, line) = (CGFloat(0), CGFloat(0), CGFloat(0))
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            // Large type can make one word wider than the row.
            if size.width > width { size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { (x, y, line) = (0, y + line + spacing, 0) }
            places.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            line = max(line, size.height)
        }
        return (places, y + line)
    }
}
