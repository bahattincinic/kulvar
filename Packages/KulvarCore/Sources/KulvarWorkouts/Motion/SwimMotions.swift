import Foundation

/// The pieces swimming drills are put together from. Everyone swims to the right, with the surface at height 0.
private enum Swim {
    typealias Span = (from: Double, to: Double)
    typealias Side = WritableKeyPath<Pose, Pose.Limbs> & Sendable
    static let sides: [(Side, Double)] = [(\Pose.right, 1), (\Pose.left, -1)]

    // MARK: Paths of a hand, relative to its shoulder. They start ahead, with the entry.

    static let crawl = Track3(
        (0.00, Vector(0.53, -0.03)), (0.12, Vector(0.52, -0.16)), (0.25, Vector(0.34, -0.38)), (0.38, Vector(0.02, -0.46)),
        (0.50, Vector(-0.36, -0.30)), (0.60, Vector(-0.54, -0.04)), (0.74, Vector(-0.22, 0.06)), (0.87, Vector(0.22, 0.10)))
    /// The fingers stay in the water on the way forward.
    static let crawlLow = Track3(
        (0.00, Vector(0.53, -0.05)), (0.12, Vector(0.52, -0.16)), (0.25, Vector(0.34, -0.38)), (0.38, Vector(0.02, -0.46)),
        (0.52, Vector(-0.36, -0.30)), (0.62, Vector(-0.44, -0.06)), (0.74, Vector(-0.12, -0.05)), (0.87, Vector(0.22, -0.04)))
    /// The thumb slides up the side to the armpit first.
    static let crawlZip = Track3(
        (0.00, Vector(0.53, -0.03)), (0.10, Vector(0.52, -0.16)), (0.20, Vector(0.34, -0.38)), (0.31, Vector(0.02, -0.46)),
        (0.43, Vector(-0.36, -0.30)), (0.54, Vector(-0.53, -0.03)), (0.66, Vector(-0.24, 0.00)), (0.78, Vector(-0.05, 0.01)),
        (0.90, Vector(0.28, 0.06)))
    /// Under water all the way.
    static let paddle = Track3(
        (0.00, Vector(0.53, -0.08)), (0.15, Vector(0.50, -0.20)), (0.30, Vector(0.28, -0.40)), (0.45, Vector(-0.05, -0.44)),
        (0.60, Vector(-0.38, -0.26)), (0.75, Vector(-0.10, -0.12)), (0.88, Vector(0.26, -0.10)))
    static let back = Track3(
        (0.00, Vector(0.54, -0.02)), (0.13, Vector(0.44, -0.24)), (0.27, Vector(0.05, -0.36)), (0.40, Vector(-0.34, -0.28)),
        (0.50, Vector(-0.53, -0.06)), (0.62, Vector(-0.40, 0.36)), (0.75, Vector(-0.02, 0.545)), (0.88, Vector(0.38, 0.38)))
    /// Outwards is positive.
    static let breast = Track3(
        (0.00, Vector(0.53, -0.03, -0.12)), (0.20, Vector(0.46, -0.08, 0.20)), (0.42, Vector(0.24, -0.26, 0.26)),
        (0.60, Vector(0.14, -0.28, -0.08)), (0.80, Vector(0.36, -0.12, -0.13)))
    static let fly = Track3(
        (0.00, Vector(0.54, -0.03, 0.0)), (0.13, Vector(0.48, -0.16, 0.12)), (0.26, Vector(0.20, -0.38, 0.10)),
        (0.38, Vector(-0.12, -0.38, -0.04)), (0.50, Vector(-0.45, -0.14, 0.02)), (0.60, Vector(-0.42, 0.08, 0.22)),
        (0.75, Vector(0.00, 0.12, 0.52)), (0.89, Vector(0.40, 0.05, 0.30)))
    static let flyUnder = Track3(
        (0.00, Vector(0.54, -0.03)), (0.15, Vector(0.48, -0.16, 0.12)), (0.30, Vector(0.20, -0.38, 0.10)),
        (0.45, Vector(-0.12, -0.38, -0.04)), (0.60, Vector(-0.45, -0.12)), (0.76, Vector(-0.05, -0.16, -0.10)), (0.90, Vector(0.32, -0.12, -0.12)))
    /// Relative to the hip, legs straight at the start.
    static let frogKick = Track3(
        (0.00, Vector(-0.84, -0.01, -0.04)), (0.30, Vector(-0.52, 0.08, 0.02)), (0.50, Vector(-0.36, 0.13, 0.16)),
        (0.66, Vector(-0.56, 0.05, 0.32)), (0.82, Vector(-0.78, -0.01, 0.14)))

    // MARK: Positions

    static func prone(depth: Double = -0.06) -> Pose {
        var pose = Pose()
        pose.pelvis = Vector(0, depth)
        pose.spine = Vector(1, 0.02)
        pose.front = Vector(0, -1)
        pose.headTilt = 0.12
        for (side, sign) in sides {
            pose[keyPath: side].elbow = Vector(0, 1, 0.5 * sign)
            pose[keyPath: side].knee = Vector(0, -1)
            pose[keyPath: side].toes = Vector(-1, -0.12)
            pose[keyPath: side].foot = Vector(-0.845, -0.01)
            pose[keyPath: side].hand = crawl[0]
        }
        return pose
    }

    static func supine() -> Pose {
        var pose = prone(depth: -0.09)
        pose.front = Vector(0, 1)
        pose.headTilt = 0.1
        for (side, sign) in sides {
            // Mostly outwards: an arm that points straight up has no other way to bend.
            pose[keyPath: side].elbow = Vector(-0.2, -0.5, sign)
            pose[keyPath: side].knee = Vector(0, 1)
            pose[keyPath: side].toes = Vector(-1, 0.1)
            pose[keyPath: side].hand = back[0.5]
        }
        return pose
    }

    /// Standing in deep water, with the head out.
    static func upright() -> Pose {
        var pose = Pose()
        pose.pelvis = Vector(0, -0.62)
        pose.front = Vector(1, 0)
        for (side, sign) in sides {
            pose[keyPath: side].hand = Vector(0.17, -0.2, -0.24 * sign)
            pose[keyPath: side].elbow = Vector(0.1, -1, 0.4 * sign)
            pose[keyPath: side].knee = Vector(1, 0)
            pose[keyPath: side].toes = Vector(0.35, -1)
        }
        return pose
    }

    static func arms(_ pose: inout Pose, _ position: Vector) {
        for (side, sign) in sides { pose[keyPath: side].hand = Vector(position.x, position.y, position.z * sign) }
    }

    /// Hands stacked in front of the head.
    static func streamline(_ pose: inout Pose) { arms(&pose, Vector(0.53, 0.02, -0.15)) }

    // MARK: Legs

    static func flutter(_ pose: inout Pose, _ moment: Double, beats: Double, height: Double = 0.12) {
        let angle = moment * beats * 2 * .pi
        let isUpright = abs(pose.spine.y) > 0.8
        let front = pose.front.y == 0 ? 1.0 : -pose.front.y
        for (side, sign) in sides {
            let lift = sin(angle) * sign
            // The knee gives on the way to the front and is straight on the way back.
            let bend = max(0, cos(angle) * sign) * 0.035
            let toes = -0.15 * front + cos(angle) * sign * 0.35
            pose[keyPath: side].foot = isUpright ? Vector(lift * height, -0.846 + bend) : Vector(-0.846 + bend, lift * height - 0.02)
            pose[keyPath: side].toes = isUpright ? Vector(0.35 - toes, -1) : Vector(-1, toes)
        }
    }

    /// The breaststroke kick, for each leg at its own moment.
    static func frog(_ pose: inout Pose, right: Double, left: Double) {
        for (side, sign) in sides {
            let phase = sign > 0 ? right : left
            var foot = frogKick[phase]
            let front = pose.front.y == 0 ? 1.0 : -pose.front.y
            foot.y *= front
            let turned = bump(phase, 0.25, 0.85)
            var toes = Vector(-1 + turned, -0.1 * front - 0.25 * turned * front, turned * sign)
            var knee = Vector(0.5, -front, 0.35 * sign)
            foot.z *= sign
            if abs(pose.spine.y) > 0.8 {
                (foot, toes) = (Vector(-foot.y, foot.x, foot.z), Vector(-toes.y, toes.x, toes.z))
                knee = Vector(1, 0.4, 0.5 * sign)
            }
            pose[keyPath: side].foot = foot
            pose[keyPath: side].toes = toes
            pose[keyPath: side].knee = knee
        }
    }

    /// A wave from the chest to the feet. It adds to whatever the body does already.
    static func dolphin(_ pose: inout Pose, _ moment: Double, beats: Double, height: Double = 1) {
        let angle = moment * beats * 2 * .pi
        let front = pose.front.y < 0 ? 1.0 : -1.0
        pose.pelvis.y += 0.05 * height * sin(angle)
        pose.spine.y -= 0.17 * height * sin(angle + 0.5)
        pose.headTilt += 0.12 * height * sin(angle + 0.5)
        for (side, _) in sides {
            let lift = sin(angle - 1.35)
            let bend = max(0, sin(angle - 0.6) * front) * 0.07 * height
            pose[keyPath: side].foot = Vector(-0.845 + bend, lift * 0.17 * height)
            pose[keyPath: side].toes = Vector(-1, 0.4 * height * sin(angle - 2.3))
        }
    }

    // MARK: Arms in turn

    /// Where an arm is on its path: resting, unless one of its strokes is under way.
    static func phase(_ moment: Double, _ strokes: [Span], rest: Double) -> Double {
        guard let stroke = strokes.first(where: { $0.from <= moment && moment < $0.to }) else { return rest }
        let share = (moment - stroke.from) / (stroke.to - stroke.from)
        // Softens the start and the end without slowing the middle much.
        return rest + share * 0.6 + share * share * (3 - 2 * share) * 0.4
    }

    /// The side whose hand is further ahead lies deeper.
    static func roll(_ pose: inout Pose, by most: Double) {
        let ahead = max(-1, min(1, (pose.right.hand.x - pose.left.hand.x) / 0.95))
        let turn = ahead * most * (pose.front.y < 0 ? 1 : -1)
        pose.shoulderRoll = turn
        pose.hipRoll = turn * 0.8
    }

    /// Freestyle put together from single strokes. Breaths go to the side of the viewer, or away from it.
    static func crawl(
        _ seconds: Double, right: [Span], left: [Span], rightRest: Double = 0, leftRest: Double = 0, path: Track3 = crawl,
        beats: Double, roll: Double = 0.65, breaths: [Span] = [], farBreaths: [Span] = [], props: Set<Motion.Prop> = [],
        change: (@Sendable (inout Pose, Double) -> Void)? = nil
    ) -> Motion {
        swim(seconds, props: props) { moment in
            var pose = prone()
            pose.right.hand = path[phase(moment, right, rest: rightRest)]
            pose.left.hand = path[phase(moment, left, rest: leftRest)]
            Swim.roll(&pose, by: roll)
            for breath in breaths { pose.headTurn -= 1.2 * bump(moment, breath.from, breath.to) }
            for breath in farBreaths { pose.headTurn += 1.2 * bump(moment, breath.from, breath.to) }
            flutter(&pose, moment, beats: beats)
            change?(&pose, moment)
            return pose
        }
    }

    static func backstroke(
        _ seconds: Double, right: [Span], left: [Span], rightRest: Double = 0.5, leftRest: Double = 0.5, beats: Double,
        roll: Double = 0.55, props: Set<Motion.Prop> = [], change: (@Sendable (inout Pose, Double) -> Void)? = nil
    ) -> Motion {
        swim(seconds, props: props) { moment in
            var pose = supine()
            pose.right.hand = back[phase(moment, right, rest: rightRest)]
            pose.left.hand = back[phase(moment, left, rest: leftRest)]
            Swim.roll(&pose, by: roll)
            flutter(&pose, moment, beats: beats)
            change?(&pose, moment)
            return pose
        }
    }

    /// Lifts the chest while the hands come together.
    static func breastPull(_ pose: inout Pose, _ phase: Double) {
        arms(&pose, breast[phase])
        let rise = bump(phase, 0.25, 1)
        pose.spine.y += 0.34 * rise
        pose.pelvis.y -= 0.05 * rise
        pose.headTilt += 0.3 * rise
    }

    static func breaststroke(
        _ seconds: Double, pulls: [Span], kicks: [Span], props: Set<Motion.Prop> = [],
        change: (@Sendable (inout Pose, Double) -> Void)? = nil
    ) -> Motion {
        swim(seconds, props: props) { moment in
            var pose = prone()
            breastPull(&pose, phase(moment, pulls, rest: 0))
            let kick = phase(moment, kicks, rest: 0)
            frog(&pose, right: kick, left: kick)
            change?(&pose, moment)
            return pose
        }
    }

    static func butterfly(
        _ seconds: Double, right: [Span], left: [Span], rest: Double = 0, beats: Double, path: Track3 = fly, breaths: [Span] = [],
        sideBreaths: [Span] = []
    ) -> Motion {
        swim(seconds) { moment in
            var pose = prone(depth: -0.11)
            pose.right.hand = path[phase(moment, right, rest: rest)]
            pose.left.hand = path[phase(moment, left, rest: 0)]
            pose.left.hand.z *= -1
            dolphin(&pose, moment, beats: beats)
            for breath in breaths {
                let rise = bump(moment, breath.from, breath.to)
                pose.spine.y += 0.22 * rise
                pose.headTilt += 0.55 * rise
            }
            for breath in sideBreaths { pose.headTurn -= 1.15 * bump(moment, breath.from, breath.to) }
            return pose
        }
    }

    static func swim(_ seconds: Double, props: Set<Motion.Prop> = [], pose: @escaping @Sendable (Double) -> Pose) -> Motion {
        var motion = Motion(seconds: seconds, props: props, pose: pose)
        motion.isInWater = true
        motion.center = Vector(-0.05, -0.05)
        motion.width = 2.6
        return motion
    }

    static func wide(_ seconds: Double, pose: @escaping @Sendable (Double) -> Pose) -> Motion {
        var motion = swim(seconds, pose: pose)
        motion.center = Vector(-0.35, -0.2)
        motion.width = 3.2
        return motion
    }

    static func inDeepWater(_ seconds: Double, pose: @escaping @Sendable (Double) -> Pose) -> Motion {
        var motion = swim(seconds, pose: pose)
        motion.center = Vector(0, -0.62)
        motion.width = 3.4
        return motion
    }

    /// Lying on the left side with the left arm ahead.
    static func onSide(_ moment: Double, beats: Double) -> Pose {
        var pose = prone(depth: -0.08)
        pose.right.hand = crawl[0.6]
        pose.shoulderRoll = -1.35
        pose.hipRoll = -1.35
        flutter(&pose, moment, beats: beats)
        return pose
    }
}

public enum SwimMotions {
    /// What to show for a drill, by its ID in `DrillLibrary`.
    public static subscript(drill: String) -> Motion? { all[drill] }

    static let all: [String: Motion] = freestyle.merging(backstroke) { $1 }.merging(breaststroke) { $1 }
        .merging(butterfly) { $1 }.merging(general) { $1 }

    private static let freestyle: [String: Motion] = [
        "streamline-kick": Swim.swim(3) {
            var pose = Swim.prone()
            Swim.streamline(&pose)
            Swim.flutter(&pose, $0, beats: 5)
            return pose
        },
        "board-kick": Swim.swim(3, props: [.board]) {
            var pose = Swim.prone(depth: -0.08)
            Swim.arms(&pose, Vector(0.5, 0.02, -0.06))
            pose.headTilt = 0.12 + 0.5 * bump($0, 0.3, 0.8)
            Swim.flutter(&pose, $0, beats: 5)
            return pose
        },
        "arms-side-kick": Swim.swim(3.4) {
            var pose = Swim.prone()
            Swim.arms(&pose, Swim.crawl[0.6])
            pose.headTurn = -1.2 * bump($0, 0.4, 0.85)
            pose.shoulderRoll = -0.45 * bump($0, 0.35, 0.9)
            Swim.flutter(&pose, $0, beats: 6)
            return pose
        },
        "side-kick": Swim.swim(4) {
            var pose = Swim.onSide($0, beats: 7)
            pose.headTurn = -0.9 * bump($0, 0.5, 0.95)
            return pose
        },
        "six-kick-switch": Swim.crawl(
            7, right: [(0.36, 0.86)], left: [(-0.14, 0.36), (0.86, 1.36)], beats: 12, roll: 1.25, change: sixKickSwitch),
        "six-three-six": Swim.swim(10) { moment in
            // Six kicks on one side, three strokes, and the same on the other.
            let half = moment < 0.5
            let local = half ? moment * 2 : moment * 2 - 1
            let turns = local < 0.42 ? 0 : progress(local, 0.42, 1) * 1.5
            let phase = (half ? 0 : 0.5) + turns
            var pose = Swim.prone()
            pose.left.hand = Swim.crawl[phase]
            pose.right.hand = Swim.crawl[phase + 0.6]
            let onSide = 1 - bump(local, 0.4, 1.02)
            Swim.roll(&pose, by: 0.65 + 0.6 * onSide)
            Swim.flutter(&pose, moment, beats: 18)
            return pose
        },
        "catch-up": Swim.crawl(3.6, right: [(0, 0.5)], left: [(0.5, 1)], beats: 6, breaths: [(0.2, 0.46)]),
        "three-quarter-catch-up": Swim.crawl(3, right: [(0.1, 0.72)], left: [(0.6, 1), (-0.4, 0.22)], beats: 5, breaths: [(0.4, 0.68)], change: threeQuarters),
        "fingertip-drag": Swim.swim(3) {
            var pose = Swim.prone()
            pose.right.hand = Swim.crawlLow[$0]
            pose.left.hand = Swim.crawlLow[$0 + 0.5]
            Swim.roll(&pose, by: 0.65)
            Swim.flutter(&pose, $0, beats: 4)
            return pose
        },
        "zipper": Swim.crawl(5, right: [(0, 0.5)], left: [(0.5, 1)], path: Swim.crawlZip, beats: 8, roll: 0.8),
        "shark-fin": Swim.swim(4) {
            var pose = Swim.onSide($0, beats: 7)
            pose.right.hand = Swim.crawl[0.6].mixed(with: Vector(-0.06, 0.02), swing($0))
            return pose
        },
        "three-touches": Swim.swim(4.5) {
            var pose = Swim.onSide($0, beats: 8)
            let path = Track3((0, Vector(-0.54, -0.04)), (0.25, Vector(-0.24, 0.0)), (0.45, Vector(-0.05, 0.03)), (0.62, Vector(0.45, 0.12)), (0.8, Vector(0.0, 0.08)))
            pose.right.hand = path[$0]
            return pose
        },
        "fist": Swim.crawl(2.6, right: [(0, 1)], left: [(-0.5, 0.5), (0.5, 1.5)], beats: 3, breaths: [(0.5, 0.85)]) { pose, _ in
            for (side, _) in Swim.sides { pose[keyPath: side].openness = 0.45 }
        },
        "single-arm-front": Swim.crawl(2.8, right: [(0, 1)], left: [], beats: 4, breaths: [(0.4, 0.8)]),
        "single-arm-side": Swim.crawl(2.8, right: [], left: [(0, 1)], rightRest: 0.6, beats: 4, roll: 0.75, breaths: [(-0.15, 0.25), (0.85, 1.25)]),
        "three-three-three": Swim.crawl(
            11, right: [(0, 0.11), (0.11, 0.22), (0.22, 0.33), (0.67, 0.81), (0.81, 0.95)],
            left: [(0.33, 0.44), (0.44, 0.55), (0.55, 0.66), (0.74, 0.88)], beats: 16),
        "front-scull": scull(Vector(0.42, -0.2), fingers: Vector(0.8, -0.6)),
        "mid-scull": scull(Vector(0.20, -0.34), fingers: Vector(0.1, -1)),
        "rear-scull": scull(Vector(-0.44, -0.12), fingers: Vector(-0.35, -1)),
        "doggy-paddle": Swim.swim(2.4, props: [.buoy]) {
            var pose = Swim.prone()
            pose.right.hand = Swim.paddle[$0]
            pose.left.hand = Swim.paddle[$0 + 0.5]
            Swim.roll(&pose, by: 0.35)
            pose.headTilt = 0.35
            return pose
        },
        "tarzan": Swim.crawl(1.9, right: [(0, 1)], left: [(-0.5, 0.5), (0.5, 1.5)], beats: 3, roll: 0.35) { pose, _ in
            pose.spine.y = 0.16
            pose.headTilt = 1.0
        },
        "sighting": Swim.crawl(
            5, right: [(0, 0.5), (0.5, 1)], left: [(-0.25, 0.25), (0.25, 0.75), (0.75, 1.25)], beats: 6, breaths: [(0.18, 0.42)]
        ) { pose, moment in
            let look = bump(moment, 0.0, 0.2)
            pose.headTilt += 0.75 * look
            pose.spine.y += 0.08 * look
        },
        "eyes-closed": normal, "stroke-count": normal,
        "breathing-3-5-7": Swim.crawl(
            7.2, right: [(0, 0.333), (0.333, 0.667), (0.667, 1)], left: [(-0.167, 0.167), (0.167, 0.5), (0.5, 0.833), (0.833, 1.167)], beats: 9,
            breaths: [(0.16, 0.3)], farBreaths: [(0.66, 0.8)]),
        "popov": Swim.swim(4.5) {
            var pose = Swim.onSide($0, beats: 8)
            let lifted = progress($0, 0.08, 0.35) - progress($0, 0.72, 0.98)
            pose.right.hand = Swim.crawl[0.6].mixed(with: Vector(0.2, 0.13), lifted)
            return pose
        },
    ]

    private static let normal = Swim.crawl(2.6, right: [(0, 1)], left: [(-0.5, 0.5), (0.5, 1.5)], beats: 3, breaths: [(0.5, 0.85)])

    /// One arm rests at the side while the other is ahead, which two resting places on one path cannot say.
    private static let sixKickSwitch: @Sendable (inout Pose, Double) -> Void = { pose, moment in
        // Kicks last from 0.0 to 0.36 and from 0.5 to 0.86; the switches fill the rest.
        let turned = progress(moment, 0.34, 0.5) - progress(moment, 0.84, 1)
        let right = 0.6 + 0.4 * progress(moment, 0.34, 0.5) + 0.6 * progress(moment, 0.84, 1)
        let left = 0.6 * progress(moment, 0.34, 0.5) + 0.4 * progress(moment, 0.84, 1)
        pose.right.hand = Swim.crawl[right]
        pose.left.hand = Swim.crawl[left]
        pose.shoulderRoll = -1.3 + 2.6 * turned
        pose.hipRoll = pose.shoulderRoll
        pose.headTurn = -0.9 * bump(moment, 0.05, 0.3)
    }

    private static let threeQuarters: @Sendable (inout Pose, Double) -> Void = { pose, moment in
        // Each arm waits ahead for a quarter of the round.
        func phase(_ moment: Double) -> Double {
            let share = moment - moment.rounded(.down)
            return share < 0.22 ? 0 : (share - 0.22) / 0.78
        }
        pose.right.hand = Swim.crawl[phase(moment)]
        pose.left.hand = Swim.crawl[phase(moment + 0.5)]
        Swim.roll(&pose, by: 0.65)
    }

    private static func scull(_ place: Vector, fingers: Vector) -> Motion {
        Swim.swim(1.6, props: [.buoy]) { moment in
            var pose = Swim.prone()
            pose.headTilt = 0.3
            Swim.arms(&pose, Vector(place.x, place.y, -0.1 + 0.3 * swing(moment)))
            for (side, sign) in Swim.sides {
                pose[keyPath: side].elbow = Vector(0, 1, 1.2 * sign)
                pose[keyPath: side].fingers = Vector(fingers.x, fingers.y, 0.5 * sin(2 * .pi * moment) * sign)
            }
            return pose
        }
    }

    private static let backstroke: [String: Motion] = [
        "back-kick-side": Swim.backstroke(3, right: [], left: [], beats: 5),
        "back-kick-streamline": Swim.swim(3) {
            var pose = Swim.supine()
            Swim.streamline(&pose)
            Swim.flutter(&pose, $0, beats: 5)
            return pose
        },
        "cup-on-forehead": Swim.backstroke(5, right: [(0, 1)], left: [(-0.5, 0.5), (0.5, 1.5)], beats: 8, props: [.cup]) { pose, _ in pose.headTilt = 0 },
        "shoulder-roll-kick": Swim.backstroke(5, right: [], left: [], beats: 9) { pose, moment in
            let turn = 0.8 * (bump(moment, 0.05, 0.5) - bump(moment, 0.55, 1))
            pose.shoulderRoll = turn
            pose.hipRoll = turn * 0.6
        },
        "back-six-kick-switch": Swim.backstroke(7, right: [], left: [], beats: 12) { pose, moment in
            let right = 0.5 * progress(moment, 0.32, 0.5) + 0.5 * progress(moment, 0.82, 1)
            pose.right.hand = Swim.back[right]
            pose.left.hand = Swim.back[right + 0.5]
            Swim.roll(&pose, by: 0.85)
        },
        "back-single-arm": Swim.backstroke(3, right: [], left: [(0, 1)], beats: 5),
        "back-double-arm": Swim.backstroke(3, right: [(0, 1)], left: [(0, 1)], beats: 5, roll: 0),
        "back-l": Swim.backstroke(5.5, right: [], left: [], beats: 9) { pose, moment in
            // Up, held at the ceiling, then on with the stroke.
            let phase = 0.5 + 0.25 * progress(moment, 0.05, 0.22) + 0.75 * progress(moment, 0.6, 1)
            pose.left.hand = Swim.back[phase]
            Swim.roll(&pose, by: 0.5)
        },
        "back-catch-up": Swim.backstroke(5, right: [], left: [], beats: 9) { pose, moment in
            // Both arms meet above the chest, where each waits for the other.
            func phase(_ moment: Double) -> Double {
                let share = moment - moment.rounded(.down)
                return 0.75 + progress(share, 0.12, 0.62)
            }
            pose.right.hand = Swim.back[phase(moment)]
            pose.left.hand = Swim.back[phase(moment + 0.5)]
            Swim.roll(&pose, by: 0.35)
        },
        "back-spin": Swim.backstroke(1.1, right: [(0, 1)], left: [(-0.5, 0.5), (0.5, 1.5)], beats: 3, roll: 0.35) { pose, _ in
            pose.spine.y = 0.42
            pose.pelvis.y = -0.16
        },
        "back-lane-line": Swim.backstroke(4, right: [(0, 1)], left: [], beats: 6, props: [.laneLine]),
    ]

    private static let breaststroke: [String: Motion] = [
        "breast-wall-kick": Swim.swim(2.8, props: [.wall(1.16)]) { moment in
            var pose = Swim.prone()
            Swim.arms(&pose, Vector(0.54, 0.06))
            pose.headTilt = 0.5
            Swim.frog(&pose, right: Swim.phase(moment, [(0, 0.75)], rest: 0), left: Swim.phase(moment, [(0, 0.75)], rest: 0))
            return pose
        },
        "breast-board-kick": Swim.swim(3, props: [.board]) { moment in
            var pose = Swim.prone(depth: -0.08)
            Swim.arms(&pose, Vector(0.5, 0.02, -0.06))
            pose.headTilt = 0.12 + 0.45 * bump(moment, 0.05, 0.5)
            let kick = Swim.phase(moment, [(0, 0.65)], rest: 0)
            Swim.frog(&pose, right: kick, left: kick)
            return pose
        },
        "heels-to-hands": Swim.swim(2.8) { moment in
            var pose = Swim.prone()
            Swim.arms(&pose, Vector(-0.45, 0.12, -0.05))
            pose.headTilt = 0.12 + 0.5 * bump(moment, 0.05, 0.5)
            let kick = Swim.phase(moment, [(0, 0.75)], rest: 0)
            Swim.frog(&pose, right: kick, left: kick)
            return pose
        },
        "breast-kick-back": Swim.swim(2.8) { moment in
            var pose = Swim.supine()
            let kick = Swim.phase(moment, [(0, 0.75)], rest: 0)
            Swim.frog(&pose, right: kick, left: kick)
            // The heels drop and the knees stay down.
            let drop = bump(kick, 0.05, 0.95)
            for (side, sign) in Swim.sides {
                pose[keyPath: side].foot.y -= 0.33 * drop
                pose[keyPath: side].knee = Vector(-0.6, 0.35, 0.6 * sign)
            }
            return pose
        },
        "eggbeater": Swim.inDeepWater(1.8) { moment in
            var pose = Swim.upright()
            pose.pelvis.y = -0.55
            Swim.arms(&pose, Vector(0.36, -0.16, 0.16))
            Swim.frog(&pose, right: moment, left: moment + 0.5)
            return pose
        },
        "two-kicks-one-pull": Swim.breaststroke(4.6, pulls: [(0, 0.34)], kicks: [(0.1, 0.42), (0.52, 0.82)]),
        "three-second-glide": Swim.breaststroke(5.2, pulls: [(0, 0.3)], kicks: [(0.1, 0.38)]),
        "breast-pull-flutter": Swim.breaststroke(2, pulls: [(0, 0.85)], kicks: []) { pose, moment in Swim.flutter(&pose, moment, beats: 4) },
        "breast-pull-dolphin": Swim.breaststroke(2.2, pulls: [(0, 0.7)], kicks: []) { pose, moment in Swim.dolphin(&pose, moment + 0.35, beats: 1, height: 0.8) },
        "breast-pull-buoy": Swim.breaststroke(2.4, pulls: [(0, 0.75)], kicks: [], props: [.buoy]),
        "breast-right-left-both": Swim.swim(7) { moment in
            var pose = Swim.prone()
            let both = Swim.phase(moment, [(0.667, 0.88)], rest: 0)
            Swim.breastPull(&pose, both)
            var right = Swim.breast[both + Swim.phase(moment, [(0, 0.21)], rest: 0)]
            var left = Swim.breast[both + Swim.phase(moment, [(0.333, 0.543)], rest: 0)]
            left.z *= -1
            right.z *= 1
            pose.right.hand = right
            pose.left.hand = left
            let kick = Swim.phase(moment, [(0.07, 0.3), (0.4, 0.63), (0.73, 0.96)], rest: 0)
            Swim.frog(&pose, right: kick, left: kick)
            return pose
        },
        "pullout": Swim.swim(7) { moment in
            var pose = Swim.prone(depth: -0.42)
            // Glide, pull to the thighs, glide, and forward again with the kick.
            let pull = 0.6 * progress(moment, 0.18, 0.4) + 0.4 * progress(moment, 0.58, 0.82)
            Swim.arms(&pose, Swim.flyUnder[pull])
            Swim.frog(&pose, right: Swim.phase(moment, [(0.6, 0.9)], rest: 0), left: Swim.phase(moment, [(0.6, 0.9)], rest: 0))
            if moment > 0.16, moment < 0.36 { Swim.dolphin(&pose, (moment - 0.16) / 0.2, beats: 1, height: bump(moment, 0.16, 0.36)) }
            return pose
        },
    ]

    private static let butterfly: [String: Motion] = [
        "body-dolphin": dolphin(2.8) { Swim.arms(&$0, Swim.crawl[0.6]) },
        "streamline-dolphin": dolphin(2.4) { Swim.streamline(&$0) },
        "underwater-dolphin": dolphin(1.8, depth: -0.42) { Swim.streamline(&$0) },
        "dolphin-back": Swim.swim(2.4) {
            var pose = Swim.supine()
            Swim.streamline(&pose)
            Swim.dolphin(&pose, $0, beats: 2, height: 0.9)
            return pose
        },
        "dolphin-side": Swim.swim(2.4) { moment in
            var pose = Swim.onSide(moment, beats: 1)
            // The wave goes to the front and back, which on the side is towards the viewer and away.
            let angle = moment * 4 * .pi
            pose.spine.z = -0.15 * sin(angle + 0.5)
            for (side, _) in Swim.sides {
                pose[keyPath: side].foot = Vector(-0.8, -0.01, 0.24 * sin(angle - 1.35))
                pose[keyPath: side].toes = Vector(-1, 0, 0.5 * sin(angle - 2.3))
                pose[keyPath: side].knee = Vector(0, 0, 1)
            }
            return pose
        },
        "fly-single-arm-front": Swim.butterfly(2.4, right: [(0, 1)], left: [], beats: 2, sideBreaths: [(0.35, 0.75)]),
        "fly-single-arm-side": Swim.butterfly(2.4, right: [], left: [(0, 1)], rest: 0.5, beats: 2, breaths: [(0.3, 0.72)]),
        "fly-2-2-2": Swim.butterfly(
            12, right: [(0, 0.166), (0.166, 0.333), (0.667, 0.833), (0.833, 1)], left: [(0.333, 0.5), (0.5, 0.667), (0.667, 0.833), (0.833, 1)],
            beats: 12, breaths: [(0.72, 0.79)]),
        "fly-three-kicks-one-pull": Swim.butterfly(4.8, right: [(0.55, 1)], left: [(0.55, 1)], beats: 4, breaths: [(0.7, 0.87)]),
        "fly-underwater-recovery": Swim.butterfly(2.8, right: [(0, 1)], left: [(0, 1)], beats: 2, path: Swim.flyUnder, breaths: [(0.3, 0.7)]),
    ]

    private static func dolphin(_ seconds: Double, depth: Double = -0.12, arms: @escaping @Sendable (inout Pose) -> Void) -> Motion {
        Swim.swim(seconds) {
            var pose = Swim.prone(depth: depth)
            arms(&pose)
            Swim.dolphin(&pose, $0, beats: 2)
            return pose
        }
    }

    private static let general: [String: Motion] = [
        "streamline-glide": Swim.swim(3.6) { moment in
            var pose = Swim.prone(depth: -0.14)
            pose.pelvis.x = -0.25 + 0.5 * swing(moment)
            Swim.streamline(&pose)
            return pose
        },
        "vertical-kick": Swim.inDeepWater(1.6) {
            var pose = Swim.upright()
            Swim.flutter(&pose, $0, beats: 4, height: 0.16)
            return pose
        },
        "mid-pool-flip": Swim.wide(3.4) { moment in
            let turn = progress(moment, 0.22, 0.78)
            var pose = tuck(turn: turn * 2 * .pi, tightness: bump(moment, 0.18, 0.82))
            pose.pelvis = Vector(-0.35, -0.08 - 0.22 * bump(moment, 0.2, 0.8))
            return pose
        },
        "flip-and-push": turn(5) { moment in
            let turn = progress(moment, 0.2, 0.5) * .pi
            let tightness = progress(moment, 0.18, 0.36) - progress(moment, 0.54, 0.7)
            var pose = tuck(turn: turn, tightness: tightness)
            let away = progress(moment, 0.56, 0.95)
            pose.pelvis = Vector(-0.5 + 0.62 * progress(moment, 0, 0.42) - 1.0 * away, -0.08 - 0.26 * progress(moment, 0.2, 0.5))
            let stretch = progress(moment, 0.42, 0.56)
            if stretch > 0 {
                for (side, sign) in Swim.sides {
                    pose[keyPath: side].hand =
                        pose[keyPath: side].hand.mixed(with: Vector(-0.52, 0, -0.15 * sign), stretch)
                        + Vector(0, 0.4 * bump(stretch, 0, 1), 0)
                }
            }
            return pose
        },
        "open-turn": turn(5) { moment in
            // In with both hands, knees under the body, and out the other way on the side.
            let turned = progress(moment, 0.24, 0.56)
            let tightness = progress(moment, 0.18, 0.4) - progress(moment, 0.6, 0.74)
            var pose = Swim.prone(depth: -0.08 - 0.3 * turned)
            let away = progress(moment, 0.6, 0.97)
            pose.pelvis.x = -0.5 + 0.18 * progress(moment, 0, 0.18) + 0.34 * progress(moment, 0.2, 0.5) - 0.95 * away
            let angle = turned * .pi
            pose.spine = Vector(cos(angle), sin(angle) + 0.02)
            pose.front = Vector(sin(angle), -cos(angle))
            let ahead = Vector(0.53 * (turned < 0.5 ? 1 : -1), 0.02)
            let near = Vector(0.1, 0.46)
            for (side, sign) in Swim.sides {
                let hand = turned < 0.5 ? ahead.mixed(with: near, turned * 2) : near.mixed(with: ahead, turned * 2 - 1)
                pose[keyPath: side].hand = Vector(hand.x, hand.y, -0.1 * sign)
                pose[keyPath: side].elbow = Vector(0, 0.2, sign)
                let straight = Vector(-0.845 * cos(angle), -0.845 * sin(angle))
                let feet = Vector(0.4, -0.12)
                pose[keyPath: side].foot = straight.mixed(with: feet, tightness)
                pose[keyPath: side].knee = pose.front + Vector(0, 0.7 * tightness)
                pose[keyPath: side].toes = Vector(-cos(angle), -sin(angle)).mixed(with: Vector(0.3, 1), tightness)
            }
            return pose
        },
    ]

    private static func turn(_ seconds: Double, pose: @escaping @Sendable (Double) -> Pose) -> Motion {
        var motion = Swim.swim(seconds, props: [.wall(0.72)], pose: pose)
        motion.isLoop = false
        motion.center = Vector(-0.25, -0.12)
        motion.width = 2.9
        return motion
    }

    /// Rolling forwards, arms at the hips, with the heels pulled up as far as `tightness` says.
    private static func tuck(turn: Double, tightness: Double) -> Pose {
        var pose = Swim.prone()
        func turned(_ vector: Vector) -> Vector { vector.turned(around: Vector(0, 0, -1), by: turn) }
        pose.spine = turned(Vector(1, -0.25 * tightness))
        pose.front = turned(Vector(0, -1))
        pose.headTilt = 0.12 - 0.7 * tightness
        for (side, sign) in Swim.sides {
            pose[keyPath: side].hand = turned(Vector(-0.47, -0.05 - 0.15 * tightness, 0))
            pose[keyPath: side].elbow = turned(Vector(0, 0.3, sign))
            pose[keyPath: side].foot = turned(Vector(-0.845, -0.01).mixed(with: Vector(-0.22, -0.32), tightness))
            pose[keyPath: side].knee = turned(Vector(0.4, -1))
            pose[keyPath: side].toes = turned(Vector(-1, -0.12))
        }
        return pose
    }
}
