import KulvarWorkouts
import SwiftUI

/// A movement that plays until it is paused. It stands still for people who asked for less motion.
struct MotionView: View {
    var motion: Motion
    var working: Set<Muscle> = []
    var isPlaying = true
    var speed = 1.0
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// Where the round stood when playing last began, so that a pause or a new speed does not jump.
    @State private var origin = 0.0
    @State private var began = Date.now

    var body: some View {
        let runs = isPlaying && !reducesMotion
        TimelineView(.animation(paused: !runs)) { timeline in
            let moment = reducesMotion ? 0.3 : moment(at: runs ? timeline.date : began)
            Canvas { context, size in
                var painter = FigurePainter()
                painter.scene = .init(isInWater: motion.isInWater, working: working, props: motion.props)
                if motion.isInWater { (painter.yaw, painter.pitch) = (-0.3, 0.12) }
                if !motion.isLoop { context.opacity = min(1, moment * 12, (1 - moment) * 12) }
                // A wide place shows more room at the sides, not a larger figure that is cut off.
                // A kickboard reaches further than the hands.
                let hasBoard = motion.props.contains(.board)
                let width = motion.width + (hasBoard ? 0.35 : 0)
                let center = Vector(motion.center.x + (hasBoard ? 0.16 : 0), motion.center.y, motion.center.z)
                let metres = max(width, width * size.width / size.height * (motion.isInWater ? 0.55 : 0.86))
                painter.draw(motion.skeleton(at: moment), in: &context, size: size, center: center, metres: metres)
            }
        }
        .onChange(of: isPlaying) { old, _ in settle(wasPlaying: old, speed: speed) }
        .onChange(of: speed) { old, _ in settle(wasPlaying: isPlaying, speed: old) }
        .accessibilityHidden(true)
    }

    private func moment(at date: Date) -> Double {
        let moment = origin + max(0, date.timeIntervalSince(began)) * speed / motion.seconds
        return moment - moment.rounded(.down)
    }

    private func settle(wasPlaying: Bool, speed: Double) {
        let now = Date.now
        if wasPlaying {
            let moment = origin + now.timeIntervalSince(began) * speed / motion.seconds
            origin = moment - moment.rounded(.down)
        }
        began = now
    }
}
