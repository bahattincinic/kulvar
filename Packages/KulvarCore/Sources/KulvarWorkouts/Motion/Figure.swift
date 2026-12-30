import Foundation

/// A point or direction in metres: x to the right, y up, z towards whoever is looking.
public struct Vector: Hashable, Sendable {
    public var x, y, z: Double

    public init(_ x: Double, _ y: Double, _ z: Double = 0) { (self.x, self.y, self.z) = (x, y, z) }

    static func + (a: Vector, b: Vector) -> Vector { Vector(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vector, b: Vector) -> Vector { Vector(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vector, k: Double) -> Vector { Vector(a.x * k, a.y * k, a.z * k) }
    static prefix func - (a: Vector) -> Vector { a * -1 }

    func dot(_ b: Vector) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: Vector) -> Vector { Vector(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var length: Double { sqrt(dot(self)) }
    var unit: Vector { length > 1e-9 ? self * (1 / length) : Vector(0, 1) }

    /// Turned around an axis by an angle in radians, counterclockwise when the axis points at the viewer.
    func turned(around axis: Vector, by angle: Double) -> Vector {
        let k = axis.unit
        return self * cos(angle) + k.cross(self) * sin(angle) + k * (k.dot(self) * (1 - cos(angle)))
    }

    func mixed(with b: Vector, _ share: Double) -> Vector { self + (b - self) * share }
}

/// The muscles the figure can light up.
public enum Muscle: String, CaseIterable, Sendable {
    case quads, hamstrings, glutes, calves, chest, back, shoulders, biceps, triceps, forearms, abs
}

/// Where the body is and where its hands and feet should go. Elbows and knees follow from that.
public struct Pose: Sendable {
    public var pelvis = Vector(0, 0)
    /// From the pelvis to the neck.
    public var spine = Vector(0, 1)
    /// Where the chest looks.
    public var front = Vector(0, 0, 1)
    /// Radians around the spine.
    public var shoulderRoll = 0.0
    public var hipRoll = 0.0
    /// Radians: to the person's left, and back.
    public var headTurn = 0.0
    public var headTilt = 0.0
    public var left = Limbs()
    public var right = Limbs()

    /// Targets relative to the shoulder and the hip, in the same directions as the scene.
    public struct Limbs: Sendable {
        public var hand = Vector(0, -0.55)
        public var elbow = Vector(0, 0, -1)
        /// Where the fingers point. Nil to go on in line with the forearm.
        public var fingers: Vector?
        /// 1 for an open hand, less for a fist.
        public var openness = 1.0
        /// False for a hand that rests while the other one has the weight.
        public var isHolding = true
        public var foot = Vector(0, -0.86)
        public var knee = Vector(0, 0, 1)
        public var toes = Vector(0, 0, 1)

        public init() {}
    }

    public init() {}
}

/// Every joint in the scene, worked out from a pose.
public struct Skeleton: Sendable {
    public struct Side: Sendable {
        public var shoulder, elbow, wrist, fingers, hip, knee, ankle, toes: Vector
        /// Which way the elbow and the knee bend, for the muscles on either side of the bone.
        public var kneeFront, elbowBack: Vector
        public var isHolding: Bool
    }

    public var pelvis, waist, chest, neck, head: Vector
    public var face: Vector
    public var crown: Vector
    /// Where the chest looks once it has rolled.
    public var front: Vector
    public var left, right: Side

    enum Size {
        static let spine = 0.50, neck = 0.12, head = 0.13
        static let shoulder = 0.185, hip = 0.095
        static let upperArm = 0.29, forearm = 0.26, hand = 0.17
        static let thigh = 0.43, shin = 0.42, foot = 0.21
    }

    public init(_ pose: Pose) {
        let spine = pose.spine.unit
        let level = (pose.front - spine * pose.front.dot(spine)).unit
        let front = level.turned(around: spine, by: pose.shoulderRoll)
        let hipFront = level.turned(around: spine, by: pose.hipRoll)
        let side = front.cross(spine)
        let hipSide = hipFront.cross(spine)

        self.front = front
        pelvis = pose.pelvis
        waist = pelvis + spine * (Size.spine * 0.42)
        chest = pelvis + spine * (Size.spine * 0.78)
        neck = pelvis + spine * Size.spine

        let up = spine.turned(around: side, by: pose.headTilt)
        face = front.turned(around: side, by: pose.headTilt).turned(around: up, by: pose.headTurn)
        head = neck + up * (Size.neck + 0.05)
        crown = up

        let (neck, pelvis) = (neck, pelvis)
        func limbs(_ limbs: Pose.Limbs, _ sign: Double) -> Side {
            let shoulder = neck - spine * 0.045 + side * (Size.shoulder * sign)
            let hip = pelvis - spine * 0.02 + hipSide * (Size.hip * sign)
            let (elbow, wrist) = Self.bend(shoulder, limbs.hand, limbs.elbow, Size.upperArm, Size.forearm)
            let (knee, ankle) = Self.bend(hip, limbs.foot, limbs.knee, Size.thigh, Size.shin)
            let fingers = wrist + (limbs.fingers?.unit ?? (wrist - elbow).unit) * (Size.hand * limbs.openness)
            func across(_ direction: Vector, _ from: Vector, _ to: Vector) -> Vector {
                let along = (to - from).unit
                return (direction - along * direction.dot(along)).unit
            }
            return Side(
                shoulder: shoulder, elbow: elbow, wrist: wrist, fingers: fingers, hip: hip, knee: knee, ankle: ankle,
                toes: ankle + limbs.toes.unit * Size.foot, kneeFront: across(limbs.knee, hip, ankle),
                elbowBack: across(limbs.elbow, shoulder, wrist), isHolding: limbs.isHolding)
        }
        right = limbs(pose.right, 1)
        left = limbs(pose.left, -1)
    }

    /// Two bones that reach for a target. The joint between them gives way in the direction of `pole`.
    private static func bend(_ root: Vector, _ target: Vector, _ pole: Vector, _ first: Double, _ second: Double) -> (Vector, Vector) {
        let direction = target.unit
        let reach = min(max(target.length, abs(first - second) + 0.02), first + second - 0.001)
        let along = (first * first + reach * reach - second * second) / (2 * first * reach)
        var aside = pole - direction * pole.dot(direction)
        if aside.length < 1e-6 { aside = Vector(0, 0, 1) - direction * direction.z }
        let joint = root + direction * (first * along) + aside.unit * (first * sqrt(max(0, 1 - along * along)))
        return (joint, root + direction * reach)
    }
}

/// A movement that repeats: asked for a moment between 0 and 1, it answers with a pose.
public struct Motion: Sendable {
    /// Things in the picture besides the body.
    public enum Prop: Hashable, Sendable {
        case board, buoy, cup, laneLine
        /// A pool wall at this distance to the right.
        case wall(Double)
        case bar, dumbbells, kettlebell
        /// A flat or raised bench: where its top runs from and to.
        case bench(Vector, Vector)
        case box(Vector, width: Double)
        case floor
        /// A bar to hang from, at this height.
        case highBar(Double)
        /// Bars along both sides, at this height.
        case parallelBars(Double)
        /// The plate the feet push against.
        case footplate
        /// A cable or band from here to the hands.
        case cable(Vector)
    }

    /// Seconds for one round.
    public var seconds: Double
    public var isInWater = false
    /// False when the end does not lead back to the start, as in a turn at the wall.
    public var isLoop = true
    public var props: Set<Prop> = []
    /// The middle of the picture, and how many metres it is wide.
    public var center = Vector(0, 0.85)
    public var width = 2.1
    public var pose: @Sendable (Double) -> Pose

    init(seconds: Double, props: Set<Prop> = [], pose: @escaping @Sendable (Double) -> Pose) {
        self.seconds = seconds
        self.props = props
        self.pose = pose
    }

    public func skeleton(at moment: Double) -> Skeleton { Skeleton(pose(moment - moment.rounded(.down))) }
}

/// Positions at set moments of a round, joined by a smooth closed curve.
struct Track3: Sendable {
    var keys: [(at: Double, to: Vector)]

    init(_ keys: (Double, Vector)...) { self.keys = keys.map { (at: $0.0, to: $0.1) } }

    subscript(moment: Double) -> Vector {
        let t = moment - moment.rounded(.down)
        let count = keys.count
        let next = keys.firstIndex { $0.at > t } ?? count
        func key(_ index: Int) -> (at: Double, to: Vector) {
            let turn = Int((Double(index) / Double(count)).rounded(.down))
            let key = keys[index - turn * count]
            return (key.at + Double(turn), key.to)
        }
        let (a, b, c, d) = (key(next - 2), key(next - 1), key(next), key(next + 1))
        let span = c.at - b.at
        let u = (t - b.at) / span
        // The slope at a key comes from its neighbours, so uneven gaps do not cause overshoot.
        let m1 = (c.to - a.to) * (span / (c.at - a.at))
        let m2 = (d.to - b.to) * (span / (d.at - b.at))
        let (u2, u3) = (u * u, u * u * u)
        return b.to * (2 * u3 - 3 * u2 + 1) + m1 * (u3 - 2 * u2 + u) + c.to * (3 * u2 - 2 * u3) + m2 * (u3 - u2)
    }
}

/// How far a moment is between two others, from 0 to 1 with soft ends.
func progress(_ moment: Double, _ from: Double, _ to: Double) -> Double {
    let share = min(max((moment - from) / (to - from), 0), 1)
    return share * share * (3 - 2 * share)
}

/// Rises to 1 at the middle of an interval and is 0 outside it.
func bump(_ moment: Double, _ from: Double, _ to: Double) -> Double {
    moment <= from || moment >= to ? 0 : pow(sin(.pi * (moment - from) / (to - from)), 2)
}

/// From 0 to 1 and back, slow at both ends.
func swing(_ moment: Double) -> Double { (1 - cos(2 * .pi * moment)) / 2 }
