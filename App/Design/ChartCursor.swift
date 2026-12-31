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
