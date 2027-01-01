import Charts
import SwiftUI

extension View {
    /// Reports the x value under the pointer or finger, and nil when it leaves.
    /// With `takesTaps` a tap is enough. Leave it out where nothing would take the choice back.
    func chartCursor<Value: Plottable>(_ value: Binding<Value?>, takesTaps: Bool = false) -> some View {
        chartOverlay { proxy in
            GeometryReader { geometry in
                let update = { (location: CGPoint) in
                    guard let frame = proxy.plotFrame else { return }
                    let plot = geometry[frame]
                    let x = min(max(location.x - plot.minX, 0), plot.width - 0.5)
                    value.wrappedValue = proxy.value(atX: x)
                }
                Rectangle()
                    .fill(.clear)
                    .contentShape(.rect)
                    .gesture(SpatialTapGesture().onEnded { update($0.location) }, isEnabled: takesTaps)
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location): update(location)
                        case .ended: value.wrappedValue = nil
                        }
                    }
                    #if os(iOS)
                        .gesture(ScrubGesture(move: update) { value.wrappedValue = nil })
                    #endif
            }
        }
    }
}

#if os(iOS)
    /// Press, then slide. SwiftUI's own long press and drag stop the page from scrolling when a swipe starts on a chart;
    /// this one gives way until the finger has rested for a moment.
    private struct ScrubGesture: UIGestureRecognizerRepresentable {
        var move: (CGPoint) -> Void
        var end: () -> Void

        func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
            let recognizer = UILongPressGestureRecognizer()
            recognizer.minimumPressDuration = 0.18
            return recognizer
        }

        func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
            switch recognizer.state {
            case .began, .changed: move(context.converter.localLocation)
            default: end()
            }
        }
    }
#endif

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
