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

/// Draws a skeleton as a body: rounded limbs that overlap by depth, lit from above.
struct FigurePainter {
    struct Look {
        var skin = Color(light: 0xD9DCE3, dark: 0xC3C8D2)
        var shade = Color(light: 0x8E95A3, dark: 0x5E6573)
        var suit = Color(light: 0x2F3440, dark: 0x3A404D)
        var working = Theme.brand
    }

    /// What belongs to a movement besides the body.
    struct Scene {
        var isInWater = false
        /// Muscles that are lit up.
        var working: Set<Muscle> = []
        var props: Set<Motion.Prop> = []
    }

    var look = Look()
    var scene = Scene()
    /// Radians the viewer walks around the figure and looks down on it.
    var yaw = -0.42
    var pitch = 0.16

    private struct Shape {
        var circles: [(center: CGPoint, radius: CGFloat)]
        var color: Color
        var shade: Color
        /// Painted onto the body, so it needs no outline.
        var isMarking: Bool
    }

    private struct Group {
        var depth: Double
        var shapes: [Shape] = []
    }

    func draw(_ body: Skeleton, in context: inout GraphicsContext, size: CGSize, center: Vector, metres: Double) {
        let scale = size.width / metres
        func flat(_ point: Vector) -> (CGPoint, Double) {
            let p = (x: point.x - center.x, y: point.y - center.y, z: point.z - center.z)
            let x = p.x * cos(yaw) + p.z * sin(yaw)
            let z = -p.x * sin(yaw) + p.z * cos(yaw)
            return (
                CGPoint(x: size.width / 2 + x * scale, y: size.height / 2 - (p.y * cos(pitch) - z * sin(pitch)) * scale),
                z * cos(pitch) + p.y * sin(pitch)
            )
        }
        // A group is outlined as one, so that no lines show where its parts meet.
        var groups: [Group] = []
        func group(at depth: Vector, lift: Double = 0) { groups.append(Group(depth: flat(depth).1 + lift)) }
        func add(_ parts: [(Vector, Double)], _ color: Color, _ shade: Color, isMarking: Bool = false) {
            groups[groups.count - 1].shapes.append(
                Shape(circles: parts.map { (flat($0.0).0, $0.1 * scale) }, color: color, shade: shade, isMarking: isMarking))
        }
        func muscle(_ muscle: Muscle, _ parts: [(Vector, Double)]) {
            if scene.working.contains(muscle) { add(parts, look.working, Color(hex: 0xD9400F), isMarking: true) }
        }
        /// Markings on the far side of a limb would shine through it.
        func faces(_ direction: Vector) -> Bool { flat(center.moved(direction, 1)).1 > -0.35 }

        let (skin, shade, suit) = (look.skin, look.shade, look.suit)
        let suitShade = Color(light: 0x171A21, dark: 0x1C2028)
        let (steel, steelShade) = (Color(hex: 0xB4BAC5), Color(hex: 0x6C727D))
        for side in [body.left, body.right] {
            group(at: side.hip.mix(side.knee, 0.55), lift: 0.01)
            add([(side.hip, 0.09), (side.hip.mix(side.knee, 0.45), 0.077), (side.knee, 0.054)], skin, shade)
            if faces(side.kneeFront) {
                muscle(.quads, [
                    (side.hip.mix(side.knee, 0.3).moved(side.kneeFront, 0.02), 0.055), (side.hip.mix(side.knee, 0.6).moved(side.kneeFront, 0.02), 0.052),
                    (side.hip.mix(side.knee, 0.88).moved(side.kneeFront, 0.012), 0.03)])
            }
            muscle(.hamstrings, [
                (side.hip.mix(side.knee, 0.35).moved(side.kneeFront, -0.028), 0.046), (side.hip.mix(side.knee, 0.9).moved(side.kneeFront, -0.016), 0.028)])
            add([(side.hip, 0.098), (side.hip.mix(side.knee, 0.36), 0.086)], suit, suitShade)
            add(
                [(side.knee, 0.054), (side.knee.mix(side.ankle, 0.3).moved(side.kneeFront, -0.014), 0.056), (side.ankle, 0.033)], skin, shade)
            muscle(.calves, [
                (side.knee.mix(side.ankle, 0.18).moved(side.kneeFront, -0.022), 0.04), (side.knee.mix(side.ankle, 0.5).moved(side.kneeFront, -0.018), 0.03)])
            let foot = side.toes.minus(side.ankle)
            add([(side.ankle.moved(foot, -0.12), 0.034), (side.ankle.moved(foot, 0.7), 0.026), (side.toes, 0.018)], skin, shade)

            group(at: side.elbow.mix(side.wrist, 0.3), lift: 0.03)
            add([(side.shoulder, 0.068), (side.shoulder.mix(side.elbow, 0.5), 0.053), (side.elbow, 0.041)], skin, shade)
            muscle(.shoulders, [(side.shoulder, 0.066), (side.shoulder.mix(side.elbow, 0.35), 0.04)])
            muscle(.biceps, [
                (side.shoulder.mix(side.elbow, 0.35).moved(side.elbowBack, -0.014), 0.036), (side.shoulder.mix(side.elbow, 0.62).moved(side.elbowBack, -0.02), 0.038),
                (side.shoulder.mix(side.elbow, 0.88).moved(side.elbowBack, -0.012), 0.024)])
            muscle(.triceps, [
                (side.shoulder.mix(side.elbow, 0.3).moved(side.elbowBack, 0.014), 0.036), (side.shoulder.mix(side.elbow, 0.6).moved(side.elbowBack, 0.018), 0.036),
                (side.shoulder.mix(side.elbow, 0.9).moved(side.elbowBack, 0.01), 0.022)])
            add([(side.elbow, 0.041), (side.elbow.mix(side.wrist, 0.3), 0.044), (side.wrist, 0.027)], skin, shade)
            muscle(.forearms, [(side.elbow.mix(side.wrist, 0.15), 0.036), (side.elbow.mix(side.wrist, 0.6), 0.028)])
            let grips = side.isHolding && !scene.isInWater && scene.props.contains { [.bar, .dumbbells, .kettlebell].contains($0) }
            add([(side.wrist, 0.027), (side.wrist.mix(side.fingers, 0.4), grips ? 0.042 : 0.034), (side.wrist.mix(side.fingers, grips ? 0.5 : 1), grips ? 0.04 : 0.014)], skin, shade)

            if side.isHolding, scene.props.contains(.dumbbells) {
                let grip = side.wrist.mix(side.fingers, 0.45)
                let across = Vector(0, 0, 1)
                for end in [-1.0, 1.0] {
                    group(at: grip.moved(across, 0.1 * end), lift: 0.03)
                    add([(grip.moved(across, 0.03 * end), 0.012), (grip.moved(across, 0.07 * end), 0.012)], steel, steelShade)
                    add([(grip.moved(across, 0.07 * end), 0.048), (grip.moved(across, 0.12 * end), 0.048)], suit, suitShade)
                }
            }
        }

        group(at: body.chest)
        add([(body.waist, 0.104), (body.left.hip, 0.094), (body.right.hip, 0.094)], skin, shade)
        add(
            [
                (body.left.shoulder.mix(body.neck, 0.22), 0.064), (body.right.shoulder.mix(body.neck, 0.22), 0.064),
                (body.chest.mix(body.left.shoulder, 0.4), 0.096), (body.chest.mix(body.right.shoulder, 0.4), 0.096), (body.waist, 0.102),
            ], skin, shade)
        if faces(body.front) {
            muscle(.abs, [(body.waist.moved(body.front, 0.05), 0.05), (body.chest.moved(body.front, 0.05), 0.045)])
            for side in [body.left, body.right] {
                muscle(.chest, [(body.chest.mix(side.shoulder, 0.3).moved(body.front, 0.05), 0.058), (body.chest.mix(side.shoulder, 0.75).moved(body.front, 0.03), 0.048)])
            }
        }
        if faces(body.front.moved(body.front, -2)) {
            for side in [body.left, body.right] {
                muscle(.back, [(body.chest.mix(side.shoulder, 0.5).moved(body.front, -0.045), 0.06), (body.waist.moved(body.front, -0.04), 0.045)])
            }
        }
        add([(body.pelvis.mix(body.waist, 0.3), 0.107), (body.left.hip, 0.1), (body.right.hip, 0.1)], suit, suitShade)
        muscle(.glutes, [
            (body.left.hip.moved(body.front, -0.045), 0.066), (body.right.hip.moved(body.front, -0.045), 0.066)])

        group(at: body.head)
        add([(body.neck.moved(body.crown, -0.03), 0.054), (body.head, 0.05)], skin, shade)
        add([(body.head.moved(body.crown, 0.045), 0.09), (body.head.moved(body.face, 0.032).moved(body.crown, -0.035), 0.058)], skin, shade)
        if scene.isInWater {
            // The cap leaves the face free, which shows where the swimmer looks.
            add([(body.head.moved(body.crown, 0.062).moved(body.face, -0.02), 0.09)], look.working, Color(hex: 0xD9400F))
            if faces(body.face) { add([(body.head.moved(body.crown, 0.02).moved(body.face, 0.085), 0.018)], suit, suitShade) }
        }

        if scene.props.contains(.bar) {
            let across = body.right.wrist.minus(body.left.wrist)
            let middle = body.left.wrist.mix(body.left.fingers, 0.4).mix(body.right.wrist.mix(body.right.fingers, 0.4), 0.5)
            let unit = across.moved(across, 1 / max(0.01, across.size) - 1)
            group(at: middle, lift: -0.05)
            add([(middle.moved(unit, -0.8), 0.013), (middle.moved(unit, 0.8), 0.013)], steel, steelShade)
            for end in [-1.0, 1.0] {
                group(at: middle.moved(unit, 0.66 * end))
                add([(middle.moved(unit, 0.6 * end), 0.012), (middle.moved(unit, 0.8 * end), 0.012)], steel, steelShade)
                plate(at: middle.moved(unit, 0.64 * end), axis: unit, radius: 0.19)
            }
        }
        func plate(at center: Vector, axis: Vector, radius: Double) {
            // A disc seen from the side is an ellipse, drawn as circles on its rim.
            var u = axis.crossed(Vector(0, 1))
            if u.size < 0.1 { u = Vector(1, 0) }
            let v = axis.crossed(u)
            let rim = (0..<20).map { step -> (Vector, Double) in
                let angle = Double(step) / 20 * 2 * .pi
                return (center.moved(u, cos(angle) * radius).moved(v, sin(angle) * radius), 0.018)
            }
            add(rim, suit, suitShade)
            add([(center.moved(axis, 0.02), 0.03)], steel, steelShade)
        }

        let foam = (Color(light: 0xF7B32B, dark: 0xF0AE2C), Color(light: 0xC98608, dark: 0xB97A06))
        for prop in scene.props {
            switch prop {
            case .board:
                let grip = body.left.fingers.mix(body.right.fingers, 0.5)
                group(at: grip, lift: -0.02)
                add([(-0.16, -0.13), (-0.16, 0.13), (0.2, -0.13), (0.2, 0.13)].map { (Vector(grip.x + $0.0, 0.0, $0.1), 0.028) }, foam.0, foam.1)
            case .buoy:
                let legs = body.left.hip.mix(body.left.knee, 0.6).mix(body.right.hip.mix(body.right.knee, 0.6), 0.5)
                group(at: legs.moved(Vector(0, 0, 1), -0.02))
                add([-0.075, 0.075].map { (legs.moved(Vector(0, 1, 0), $0), 0.07) }, foam.0, foam.1)
            case .cup:
                let brow = body.head.moved(body.crown, 0.03).moved(body.face, 0.1)
                group(at: brow, lift: 0.05)
                add([(brow, 0.026), (brow.moved(Vector(0, 1, 0), 0.075), 0.034)], .white, foam.0)
            case .laneLine:
                group(at: Vector(0, 0, -0.4), lift: -0.3)
                for step in -9...9 {
                    let x = Double(step) * 0.17
                    add([(Vector(x - 0.055, 0, -0.4), 0.034), (Vector(x + 0.055, 0, -0.4), 0.034)], step.isMultiple(of: 2) ? look.working : .white, foam.1)
                }
            case .wall(let x):
                group(at: Vector(0, 0, -1), lift: -1)
                add([(x + 0.05, 0.12), (x + 0.6, 0.12), (x + 0.05, -1.6), (x + 0.6, -1.6)].map { (Vector($0.0, $0.1), 0.02) }, suit.opacity(0.35), suit.opacity(0.5))
            case .floor:
                group(at: Vector(0, 0, -2), lift: -3)
                add([(-1.4, -0.45), (1.4, -0.45), (-1.4, 0.45), (1.4, 0.45)].map { (Vector($0.0, -0.03, $0.1), 0.01) }, Theme.raised, Theme.raised)
            case .bench(let from, let to):
                group(at: from.mix(to, 0.5), lift: -0.3)
                for foot in [from.mix(to, 0.12), from.mix(to, 0.88)] {
                    add([(foot, 0.022), (Vector(foot.x, 0, 0), 0.022)], steel, steelShade)
                }
                add([(from, -0.13), (from, 0.13), (to, -0.13), (to, 0.13)].map { (Vector($0.0.x, $0.0.y - 0.035, $0.1), 0.035) }, suit, suitShade)
            case .box(let top, let width):
                group(at: top, lift: -0.4)
                add(
                    [(-0.5, 0), (0.5, 0)].flatMap { x, _ in
                        [-0.24, 0.24].flatMap { z in [0.02, top.y - 0.02].map { (Vector(top.x + x * width, $0, z), 0.02) } }
                    }, Theme.raised, Color(hex: 0x9298A4))
            case .highBar(let height):
                group(at: Vector(0, height, 0), lift: 0.02)
                add([(Vector(0, height, -0.6), 0.016), (Vector(0, height, 0.6), 0.016)], steel, steelShade)
            case .parallelBars(let height):
                for z in [-0.27, 0.27] {
                    group(at: Vector(0, height, z), lift: z > 0 ? 0.03 : -0.1)
                    add([(Vector(-0.4, height, z), 0.016), (Vector(0.4, height, z), 0.016)], steel, steelShade)
                    add([(Vector(-0.4, height, z), 0.016), (Vector(-0.4, 0, z), 0.016)], steel, steelShade)
                }
            case .footplate:
                let feet = body.left.ankle.mix(body.right.ankle, 0.5)
                let away = Vector(0.8, 0.6), along = Vector(-0.6, 0.8)
                group(at: feet, lift: -0.2)
                add([(-0.16, -0.26), (-0.16, 0.26), (0.3, -0.26), (0.3, 0.26)].map {
                    (feet.moved(away, 0.09).moved(along, $0.0).moved(Vector(0, 0, 1), $0.1), 0.025)
                }, steel, steelShade)
            case .cable(let anchor):
                for side in [body.left, body.right] where side.isHolding {
                    group(at: anchor.mix(side.wrist, 0.5), lift: 0.05)
                    add([(anchor, 0.008), (side.wrist.mix(side.fingers, 0.45), 0.008)], steel, steelShade)
                }
            case .kettlebell:
                let grip = body.left.fingers.mix(body.right.fingers, 0.5)
                let below = grip.minus(body.left.elbow.mix(body.right.elbow, 0.5))
                let unit = below.moved(below, 1 / max(0.01, below.size) - 1)
                group(at: grip, lift: 0.02)
                add([(grip.moved(unit, 0.02), 0.045)], steel, steelShade)
                add([(grip.moved(unit, 0.12), 0.09)], suit, suitShade)
            case .bar, .dumbbells: break
            }
        }

        if scene.isInWater { water(&context, size: size, surface: flat(Vector(0, 0)).0.y, behind: true) }
        for group in groups.sorted(by: { $0.depth < $1.depth }) {
            let paths = group.shapes.map { Self.hull($0.circles) }
            for (path, shape) in zip(paths, group.shapes) where !shape.isMarking {
                context.stroke(path, with: .color(suitShade.opacity(0.7)), style: StrokeStyle(lineWidth: max(1.2, scale * 0.011), lineJoin: .round))
            }
            for (path, shape) in zip(paths, group.shapes) {
                let box = path.boundingRect
                context.fill(
                    path,
                    with: .linearGradient(
                        Gradient(stops: [.init(color: shape.color, location: 0.4), .init(color: shape.shade, location: 1.2)]),
                        startPoint: CGPoint(x: box.midX - box.height * 0.15, y: box.minY), endPoint: CGPoint(x: box.midX + box.height * 0.15, y: box.maxY)))
            }
        }
        if scene.isInWater { water(&context, size: size, surface: flat(Vector(0, 0)).0.y, behind: false) }
    }

    private func water(_ context: inout GraphicsContext, size: CGSize, surface: CGFloat, behind: Bool) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: surface))
        for x in stride(from: 0, through: size.width, by: 4) {
            path.addLine(to: CGPoint(x: x, y: surface + sin(x / size.width * 26) * size.width * 0.003))
        }
        let line = path
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.addLine(to: CGPoint(x: 0, y: size.height))
        let blue = Color(light: 0x2C9BD6, dark: 0x2A8FCB)
        context.fill(
            path,
            with: .linearGradient(
                Gradient(colors: [blue.opacity(behind ? 0.28 : 0.2), blue.opacity(behind ? 0.5 : 0.3)]),
                startPoint: CGPoint(x: 0, y: surface), endPoint: CGPoint(x: 0, y: size.height)))
        if !behind { context.stroke(line, with: .color(.white.opacity(0.75)), lineWidth: 1.5) }
    }

    /// The outline of a rubber band around circles.
    private static func hull(_ circles: [(center: CGPoint, radius: CGFloat)]) -> Path {
        var points = circles.flatMap { circle in
            (0..<28).map { step in
                let angle = Double(step) / 28 * 2 * .pi
                return CGPoint(x: circle.center.x + cos(angle) * circle.radius, y: circle.center.y + sin(angle) * circle.radius)
            }
        }
        points.sort { ($0.x, $0.y) < ($1.x, $1.y) }
        func half(_ points: some Sequence<CGPoint>) -> [CGPoint] {
            var result: [CGPoint] = []
            for point in points {
                while result.count > 1 {
                    let (a, b) = (result[result.count - 2], result[result.count - 1])
                    if (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x) > 0 { break }
                    result.removeLast()
                }
                result.append(point)
            }
            return result.dropLast()
        }
        var path = Path()
        path.addLines(half(points) + half(points.reversed()))
        path.closeSubpath()
        return path
    }
}

extension Vector {
    func mix(_ other: Vector, _ share: Double) -> Vector {
        Vector(x + (other.x - x) * share, y + (other.y - y) * share, z + (other.z - z) * share)
    }
    var size: Double { (x * x + y * y + z * z).squareRoot() }
    func crossed(_ b: Vector) -> Vector { Vector(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    func minus(_ other: Vector) -> Vector { Vector(x - other.x, y - other.y, z - other.z) }
    func moved(_ direction: Vector, _ amount: Double) -> Vector {
        Vector(x + direction.x * amount, y + direction.y * amount, z + direction.z * amount)
    }
}
