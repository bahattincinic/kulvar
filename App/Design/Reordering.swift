import SwiftUI

/// Moves rows by dragging them. For the Mac, where a list inside a sheet cannot be relied on to start a drag.
@MainActor @Observable
final class Reordering<ID: Hashable> {
    private(set) var dragged: ID?
    /// Where the top of the dragged row should be, in the window.
    private var top: CGFloat = 0
    /// Where each row is laid out, whatever it is dragged to.
    fileprivate var frames: [ID: CGRect] = [:]
    @ObservationIgnored private var grip: CGFloat = 0

    fileprivate func offset(of id: ID) -> CGFloat {
        guard dragged == id, let frame = frames[id] else { return 0 }
        return top - frame.minY
    }

    /// Changes places with a neighbour once the row covers half of it. `move` is what `onMove` would be given.
    fileprivate func drag(_ id: ID, from start: CGFloat, to location: CGFloat, in order: [ID], move: (IndexSet, Int) -> Void) {
        guard let frame = frames[id], let index = order.firstIndex(of: id) else { return }
        if dragged != id {
            dragged = id
            grip = start - frame.minY
        }
        top = location - grip
        if index + 1 < order.count, let next = frames[order[index + 1]], top + frame.height > next.midY {
            trade(id, frame, with: order[index + 1], next)
            withAnimation(.snappy(duration: 0.2)) { move([index], index + 2) }
        } else if index > 0, let previous = frames[order[index - 1]], top < previous.midY {
            trade(id, frame, with: order[index - 1], previous)
            withAnimation(.snappy(duration: 0.2)) { move([index], index - 1) }
        }
    }

    /// The new layout is measured a moment later. Until then the next movement must not see the old one.
    private func trade(_ id: ID, _ frame: CGRect, with other: ID, _ place: CGRect) {
        let isDown = place.minY > frame.minY
        frames[id]?.origin.y = isDown ? place.maxY - frame.height : place.minY
        frames[other]?.origin.y = isDown ? frame.minY : frame.maxY - place.height
    }

    fileprivate func drop() { withAnimation(.snappy(duration: 0.2)) { dragged = nil } }
}

extension View {
    /// Lays the row out as one that can be dragged. What starts the drag has `reorderHandle`.
    func reorderable<ID: Hashable>(_ id: ID, in reordering: Reordering<ID>) -> some View {
        let isDragged = reordering.dragged == id
        return background {
            // Hides the rows it passes over.
            if isDragged {
                RoundedRectangle(cornerRadius: 8).fill(Theme.card).shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    .padding(.horizontal, -6).padding(.vertical, -4)
            }
        }
        .offset(y: reordering.offset(of: id))
        .zIndex(isDragged ? 1 : 0)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            reordering.frames[id] = $0
        }
        // The row under the pointer follows it at once. Only the others slide.
        .transaction { if isDragged { $0.animation = nil } }
    }

    func reorderHandle<ID: Hashable>(
        _ id: ID, in reordering: Reordering<ID>, order: [ID], move: @escaping (IndexSet, Int) -> Void
    ) -> some View {
        contentShape(.rect).gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { reordering.drag(id, from: $0.startLocation.y, to: $0.location.y, in: order, move: move) }
                .onEnded { _ in reordering.drop() })
    }
}
