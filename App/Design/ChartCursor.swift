import Charts
import SwiftUI

extension View {
    /// Reports the x value under the pointer or finger, and nil when it leaves.
    func chartCursor<Value: Plottable>(_ value: Binding<Value?>) -> some View {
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
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location): update(location)
                        case .ended: value.wrappedValue = nil
                        }
                    }
                    #if os(iOS)
                        // Press first, so a swipe over the chart still scrolls the page.
                        .gesture(
                            LongPressGesture(minimumDuration: 0.12)
                                .sequenced(before: DragGesture(minimumDistance: 0))
                                .onChanged { if case .second(_, let drag?) = $0 { update(drag.location) } }
                                .onEnded { _ in value.wrappedValue = nil })
                    #endif
            }
        }
    }
}
