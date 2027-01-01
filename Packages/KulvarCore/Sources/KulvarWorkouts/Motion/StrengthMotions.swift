import Foundation

/// The movements most strength exercises are variations of. The figure looks to the right and stands at height 0.
public enum StrengthPattern: String, CaseIterable, Sendable {
    case squat, frontSquat, lunge, hinge, kettlebellSwing, bridge, calfRaise, legPress, legExtension, legCurl
    case pushUp, benchPress, inclinePress, fly, dip, overheadPress, lateralRaise, frontRaise, shrug, uprightRow
    case bentRow, seatedRow, pullUp, pulldown, pullover
    case curl, hammerCurl, wristCurl, pushdown, overheadExtension, lyingExtension, kickback
    case crunch, legRaise, hangingLegRaise, twist, plank, mountainClimber, sideBend, jumpingJack
    case reverseFly, backExtension, sidePlank, bicycleCrunch, run, clean, snatch, thruster, hipAbduction, hipExtension
    case rollout, straightArmPulldown, barDip, invertedRow, chestPress, stepUp
}

public enum Load: Hashable, Sendable { case none, bar, dumbbells, kettlebell, cable }

private typealias Side = WritableKeyPath<Pose, Pose.Limbs> & Sendable
private let sides: [(Side, Double)] = [(\Pose.right, 1), (\Pose.left, -1)]

extension StrengthPattern {
    public func motion(with load: Load, isSeated: Bool = false, arms: Arms = .both) -> Motion {
        let isSeated = isSeated && canSit
        let arms = movesOnlyArms ? arms : .both
        var props = props(load)
        if isSeated { props.insert(.bench(Vector(-0.36, 0.46), Vector(0.14, 0.46))) }
        var motion = Motion(seconds: arms == .alternating ? seconds * 1.4 : seconds, props: props) { [self] moment in
            func at(_ moment: Double) -> Pose {
                var pose = pose(moment, load)
                if isSeated {
                    let seat = Self.seated(height: 0.46)
                    pose.pelvis = seat.pelvis
                    for (side, _) in sides {
                        pose[keyPath: side].foot = seat[keyPath: side].foot
                        pose[keyPath: side].knee = seat[keyPath: side].knee
                        pose[keyPath: side].toes = seat[keyPath: side].toes
                    }
                    if self == .calfRaise {
                        // The weight rests on the knees.
                        let up = swing(moment)
                        for (side, sign) in sides {
                            pose[keyPath: side].foot.y += 0.07 * up
                            pose[keyPath: side].toes = Vector(1, -0.13 - 0.6 * up, sign * 0.15)
                            pose[keyPath: side].hand = Vector(0.36, -0.34 + 0.06 * up, 0)
                            pose[keyPath: side].elbow = Vector(-0.6, -0.6, 0.4 * sign)
                            pose[keyPath: side].fingers = nil
                        }
                    }
                }
                return pose
            }
            switch arms {
            case .both: return at(moment)
            case .single:
                var pose = at(moment)
                pose.left.hand = Vector(0.06, -0.42, 0.02)
                pose.left.elbow = Vector(-0.6, 0, -1)
                pose.left.fingers = nil
                pose.left.isHolding = false
                return pose
            case .alternating:
                // One arm works while the other waits where the movement starts.
                var pose = at(min(moment * 2, 1).truncatingRemainder(dividingBy: 1))
                let other = at(max(moment * 2 - 1, 0))
                pose.left.hand = other.left.hand
                pose.left.elbow = other.left.elbow
                pose.left.fingers = other.left.fingers
                return pose
            }
        }
        (motion.center, motion.width) = view
        return motion
    }

    public enum Arms: Sendable { case both, single, alternating }

    private var canSit: Bool {
        switch self {
        case .overheadPress, .lateralRaise, .frontRaise, .shrug, .curl, .hammerCurl, .overheadExtension, .calfRaise: true
        default: false
        }
    }

    private var movesOnlyArms: Bool {
        switch self {
        case .benchPress, .inclinePress, .fly, .overheadPress, .lateralRaise, .frontRaise, .bentRow, .curl, .hammerCurl, .wristCurl,
            .pushdown, .overheadExtension, .lyingExtension, .kickback, .reverseFly, .chestPress, .pulldown, .seatedRow, .uprightRow:
            true
        default: false
        }
    }

    private var seconds: Double {
        switch self {
        case .plank: 4
        case .mountainClimber, .jumpingJack: 1.2
        case .kettlebellSwing: 1.8
        case .run: 0.8
        case .bicycleCrunch: 1.8
        case .calfRaise, .shrug, .wristCurl: 2.2
        default: 3
        }
    }

    private var view: (Vector, Double) {
        switch self {
        case .pushUp, .plank, .mountainClimber, .backExtension, .sidePlank: (Vector(0.1, 0.35), 2.3)
        case .bridge, .crunch, .legRaise, .twist, .bicycleCrunch: (Vector(0, 0.42), 2.3)
        case .benchPress, .fly, .lyingExtension, .pullover, .legCurl: (Vector(0, 0.62), 2.4)
        case .overheadPress, .overheadExtension, .jumpingJack, .snatch, .thruster, .stepUp: (Vector(0, 1.08), 2.6)
        case .invertedRow, .rollout: (Vector(0.1, 0.55), 2.3)
        case .barDip, .calfRaise, .straightArmPulldown: (Vector(0, 0.98), 2.4)
        case .pullUp, .hangingLegRaise: (Vector(0.1, 1.25), 2.8)
        case .pulldown: (Vector(0.1, 0.95), 2.5)
        default: (Vector(0, 0.85), 2.2)
        }
    }

    private func props(_ load: Load) -> Set<Motion.Prop> {
        var props: Set<Motion.Prop> = [.floor]
        switch load {
        case .bar: props.insert(.bar)
        case .dumbbells: props.insert(.dumbbells)
        case .kettlebell: props.insert(.kettlebell)
        case .none, .cable: break
        }
        let bench = Motion.Prop.bench(Vector(-0.62, 0.42), Vector(0.62, 0.42))
        switch self {
        case .benchPress, .fly, .lyingExtension, .pullover, .legCurl: props.insert(bench)
        case .inclinePress: props.formUnion([.bench(Vector(-0.62, 0.98), Vector(-0.05, 0.42)), .bench(Vector(-0.05, 0.42), Vector(0.3, 0.42))])
        case .legPress: props.formUnion([.bench(Vector(-0.95, 0.82), Vector(-0.42, 0.38)), .bench(Vector(-0.42, 0.38), Vector(-0.2, 0.38)), .footplate])
        case .legExtension, .wristCurl: props.insert(.bench(Vector(-0.3, 0.46), Vector(0.24, 0.46)))
        case .seatedRow: props.insert(.bench(Vector(-0.5, 0.3), Vector(0.15, 0.3)))
        case .pulldown: props.insert(.bench(Vector(-0.25, 0.46), Vector(0.24, 0.46)))
        case .chestPress: props.formUnion([.bench(Vector(-0.36, 0.46), Vector(0.14, 0.46))])
        case .barDip: props.insert(.parallelBars(1.0))
        case .invertedRow: props.insert(.highBar(0.98))
        case .stepUp: props.insert(.box(Vector(0.42, 0.36), width: 0.42))
        case .dip: props.insert(.box(Vector(-0.36, 0.5), width: 0.34))
        case .pullUp, .hangingLegRaise: props.insert(.highBar(2.12))
        default: break
        }
        if load == .cable {
            switch self {
            case .pulldown, .pushdown: props.insert(.cable(Vector(0.42, 2.2)))
            case .straightArmPulldown, .twist: props.insert(.cable(Vector(0.95, 1.9)))
            case .seatedRow: props.insert(.cable(Vector(1.15, 0.62)))
            case .fly, .benchPress, .lyingExtension, .pullover, .inclinePress, .chestPress: props.insert(.cable(Vector(-1.1, 0.2)))
            default: props.insert(.cable(Vector(0.55, 0.05)))
            }
        }
        return props
    }

    // MARK: Positions

    /// Feet stay on the floor at the given distance ahead while the hips are anywhere.
    private static func plant(_ pose: inout Pose, x: Double = 0, width: Double = 0.13, height: Double = 0.06) {
        for (side, sign) in sides {
            pose[keyPath: side].foot = Vector(x, height, sign * width) - pose.pelvis - Vector(0, 0, sign * 0.095)
            pose[keyPath: side].knee = Vector(1, 0.15, sign * 0.2)
            pose[keyPath: side].toes = Vector(1, -0.13, sign * 0.15)
        }
    }

    private static func standing(lean: Double = 0.02) -> Pose {
        var pose = Pose()
        pose.pelvis = Vector(0, 0.90)
        pose.spine = Vector(lean, 1)
        pose.front = Vector(1, 0)
        plant(&pose)
        hands(&pose, Vector(0.04, -0.54, 0.05), elbow: Vector(-1, 0))
        return pose
    }

    private static func hands(_ pose: inout Pose, _ target: Vector, elbow: Vector, fingers: Vector? = nil) {
        for (side, sign) in sides {
            func mirrored(_ vector: Vector) -> Vector { Vector(vector.x, vector.y, vector.z * sign) }
            pose[keyPath: side].hand = mirrored(target)
            pose[keyPath: side].elbow = mirrored(elbow)
            pose[keyPath: side].fingers = fingers.map(mirrored)
        }
    }

    /// Hips hinge back over straight-ish legs. `depth` 1 has the trunk nearly level.
    private static func hinged(_ depth: Double) -> Pose {
        var pose = standing()
        pose.pelvis = Vector(-0.2 * depth, 0.90 - 0.07 * depth)
        pose.spine = Vector(0.03 + 1.5 * depth, 1)
        pose.headTilt = 0.35 * depth
        plant(&pose)
        return pose
    }

    /// On the back, head to the left, with the hips at the given place and the feet on the floor.
    private static func onBack(height: Double, x: Double = 0.12) -> Pose {
        var pose = Pose()
        pose.pelvis = Vector(x, height + 0.1)
        pose.spine = Vector(-1, 0)
        pose.front = Vector(0, 1)
        for (side, sign) in sides {
            pose[keyPath: side].foot = Vector(x + (height > 0.2 ? 0.5 : 0.42), 0.06, sign * 0.17) - pose.pelvis - Vector(0, 0, sign * 0.095)
            pose[keyPath: side].knee = Vector(0.3, 1)
            pose[keyPath: side].toes = Vector(1, -0.1)
        }
        return pose
    }

    /// On hands and toes, or on forearms, head to the right.
    private static func plank(height: Double) -> Pose {
        var pose = Pose()
        pose.front = Vector(0, -1)
        // The body turns around the toes.
        let toes = Vector(-0.98, 0.1)
        let rise = height - 0.1
        let slope = Vector((1.34 * 1.34 - rise * rise).squareRoot(), rise).unit
        pose.spine = slope
        pose.pelvis = toes + slope * 0.87
        pose.headTilt = 0.15
        for (side, _) in sides {
            pose[keyPath: side].foot = -slope * 0.848
            pose[keyPath: side].knee = Vector(0, -1)
            pose[keyPath: side].toes = Vector(0.35, -1)
        }
        return pose
    }

    /// Sitting on something, thighs level.
    private static func seated(height: Double, lean: Double = 0) -> Pose {
        var pose = Pose()
        pose.pelvis = Vector(-0.12, height + 0.1)
        pose.spine = Vector(lean, 1)
        pose.front = Vector(1, 0)
        plant(&pose, x: 0.36, width: 0.15)
        return pose
    }

    // MARK: Movements

    private func pose(_ moment: Double, _ load: Load) -> Pose {
        typealias P = StrengthPattern
        let share = swing(moment)
        switch self {
        case .squat, .frontSquat:
            var pose = Pose()
            pose.pelvis = Vector(-0.30 * share, 0.90 - 0.46 * share)
            pose.spine = Vector(0.06 + (self == .squat ? 0.62 : 0.4) * share, 1)
            pose.front = Vector(1, 0)
            pose.headTilt = 0.05 + 0.4 * share
            P.plant(&pose, x: 0.02, width: 0.17)
            for (side, sign) in sides { pose[keyPath: side].knee = Vector(1, 0.1, sign * 0.35) }
            switch (self, load) {
            case (.squat, .bar): P.hands(&pose, Vector(-0.02, 0.06, 0.22), elbow: Vector(-0.5, -1, 0.2), fingers: Vector(0.4, 1))
            case (.squat, .dumbbells): P.hands(&pose, Vector(0.04, -0.54, 0.08), elbow: Vector(-1, 0))
            case (_, .none): P.hands(&pose, Vector(0.2 + 0.32 * share, -0.45 + 0.42 * share), elbow: Vector(0, -1))
            default: P.hands(&pose, Vector(0.22, -0.02, -0.06), elbow: Vector(0.3, -1, 0.3), fingers: Vector(0.1, 1))
            }
            return pose
        case .lunge:
            var pose = P.standing(lean: 0.05)
            pose.pelvis = Vector(0, 0.86 - 0.36 * share)
            for (side, x, isFront) in [(\Pose.right as Side, 0.42, true), (\Pose.left as Side, -0.5, false)] {
                pose[keyPath: side].foot = Vector(x, isFront ? 0.06 : 0.11, 0) - Vector(pose.pelvis.x, pose.pelvis.y)
                pose[keyPath: side].knee = Vector(1, 0)
                pose[keyPath: side].toes = Vector(1, isFront ? -0.13 : -0.6)
            }
            if load == .bar { P.hands(&pose, Vector(-0.02, 0.06, 0.22), elbow: Vector(-0.5, -1, 0.2), fingers: Vector(0.4, 1)) }
            return pose
        case .hinge:
            var pose = P.hinged(share)
            P.hands(&pose, Vector(0.1 + 0.02 * share, -0.53, 0.04), elbow: Vector(-0.3, 0, 1), fingers: Vector(0, -1))
            return pose
        case .kettlebellSwing:
            var pose = P.hinged(1 - share)
            P.hands(&pose, Vector(-0.2 + 0.74 * share, -0.5 + 0.48 * share, -0.13), elbow: Vector(0, -0.3, 1))
            return pose
        case .bridge:
            var pose = P.onBack(height: 0.02)
            pose.pelvis.y += 0.26 * share
            pose.spine = Vector(-1, -0.52 * share)
            pose.headTilt = -0.45 * share
            for (side, sign) in sides { pose[keyPath: side].foot = Vector(0.54, 0.06, sign * 0.17) - pose.pelvis - Vector(0, 0, sign * 0.095) }
            // A bar rests on the hips; without one the arms lie on the floor.
            P.hands(&pose, load == .none ? Vector(0.5, -0.02, 0.1) : Vector(0.42, 0.16, 0.05), elbow: Vector(0, -0.2, 1))
            return pose
        case .calfRaise:
            var pose = P.standing()
            pose.pelvis.y += 0.09 * share
            P.plant(&pose, height: 0.06 + 0.09 * share)
            for (side, sign) in sides { pose[keyPath: side].toes = Vector(1, -0.13 - 0.5 * share, sign * 0.15) }
            if load == .bar { P.hands(&pose, Vector(-0.02, 0.06, 0.22), elbow: Vector(-0.5, -1, 0.2), fingers: Vector(0.4, 1)) }
            return pose
        case .legPress:
            var pose = Pose()
            pose.pelvis = Vector(-0.36, 0.5)
            pose.spine = Vector(-0.77, 0.64)
            pose.front = Vector(0.64, 0.77)
            pose.headTilt = -0.3
            let reach = 0.42 + 0.40 * share
            for (side, sign) in sides {
                pose[keyPath: side].foot = Vector(0.8 * reach, 0.6 * reach, sign * 0.06)
                pose[keyPath: side].knee = Vector(-0.4, 1, sign * 0.2)
                pose[keyPath: side].toes = Vector(-0.55, 0.8)
            }
            P.hands(&pose, Vector(0.4, -0.3, 0.08), elbow: Vector(-0.5, -0.5, 0.3))
            return pose
        case .legExtension:
            var pose = P.seated(height: 0.46, lean: -0.12)
            let angle = 0.1 + 1.35 * share
            for (side, sign) in sides {
                pose[keyPath: side].foot = Vector(0.42 + 0.41 * sin(angle), 0.02 - 0.41 * cos(angle), sign * 0.02)
                pose[keyPath: side].knee = Vector(0.4, 1)
                pose[keyPath: side].toes = Vector(cos(angle), sin(angle) + 0.1)
            }
            P.hands(&pose, Vector(0.02, -0.5, 0.06), elbow: Vector(-1, 0))
            return pose
        case .legCurl:
            var pose = P.plank(height: 0.5)
            pose.pelvis = Vector(-0.05, 0.53)
            pose.spine = Vector(1, 0)
            let angle = 1.75 * share
            for (side, _) in sides {
                pose[keyPath: side].foot = Vector(-0.425 - 0.41 * cos(angle), 0.41 * sin(angle))
                pose[keyPath: side].knee = Vector(-0.3, -1)
                pose[keyPath: side].toes = Vector(-cos(angle) * 0.3 - sin(angle), sin(angle) * 0.3 - cos(angle))
            }
            P.hands(&pose, Vector(0.12, -0.42, 0.06), elbow: Vector(0.4, 0, 1))
            return pose
        case .pushUp:
            let height = 0.60 - 0.36 * share
            var pose = P.plank(height: height)
            let shoulder = Skeleton(pose).right.shoulder
            P.hands(&pose, Vector(0.34 - shoulder.x, 0.05 - shoulder.y, 0.09), elbow: Vector(-1, 0.3, 0.7), fingers: Vector(1, -0.1))
            return pose
        case .plank:
            var pose = P.plank(height: 0.36 + 0.012 * share)
            for (side, _) in sides {
                pose[keyPath: side].hand = Vector(0.26, -0.28)
                pose[keyPath: side].elbow = Vector(-0.6, -1)
                pose[keyPath: side].fingers = Vector(1, 0)
            }
            return pose
        case .mountainClimber:
            var pose = P.plank(height: 0.60)
            let shoulder = Skeleton(pose).right.shoulder
            P.hands(&pose, Vector(0.34 - shoulder.x, 0.05 - shoulder.y, 0.04), elbow: Vector(-1, 0.3, 0.7), fingers: Vector(1, -0.1))
            for (side, sign) in sides {
                let drawn = sign > 0 ? share : 1 - share
                pose[keyPath: side].foot = pose[keyPath: side].foot.mixed(with: Vector(-0.12, -0.36), drawn)
                pose[keyPath: side].knee = Vector(0.7, -0.7)
            }
            return pose
        case .benchPress, .fly, .lyingExtension, .pullover:
            var pose = P.onBack(height: 0.42)
            pose.headTilt = -0.05
            switch self {
            case .benchPress:
                P.hands(&pose, Vector(0.06 * share, 0.54 - 0.40 * share, 0.14), elbow: Vector(0.45, -0.5, 1), fingers: Vector(0, 1))
            case .fly:
                let angle = 1.3 * share
                P.hands(&pose, Vector(0.02, 0.52 * cos(angle), -0.1 + 0.58 * sin(angle)), elbow: Vector(0.2, -1, 0.5), fingers: Vector(0, 1))
            case .lyingExtension:
                let angle = 1.85 * share
                P.hands(&pose, Vector(-0.05, 0.285) + Vector(-sin(angle), cos(angle)) * 0.26, elbow: Vector(0.8, 1, 0.1), fingers: Vector(-sin(angle), cos(angle)))
            default:
                let angle = 1.45 * share
                P.hands(&pose, Vector(-sin(angle), cos(angle)) * 0.535 + Vector(0, 0, -0.12), elbow: Vector(0.2, 0.4, 1))
            }
            return pose
        case .inclinePress:
            var pose = P.seated(height: 0.42)
            pose.pelvis = Vector(-0.04, 0.55)
            pose.spine = Vector(-0.72, 0.7)
            pose.front = Vector(0.7, 0.72)
            P.plant(&pose, x: 0.42, width: 0.17)
            P.hands(&pose, Vector(0.1 + 0.05 * share, 0.53 - 0.42 * share, 0.13), elbow: Vector(0.4, -0.7, 1), fingers: Vector(0.1, 1))
            return pose
        case .dip:
            var pose = Pose()
            pose.pelvis = Vector(-0.12, 0.62 - 0.27 * share)
            pose.spine = Vector(0.04, 1)
            pose.front = Vector(1, 0)
            P.plant(&pose, x: 0.55, width: 0.1)
            for (side, sign) in sides {
                let shoulder = Skeleton(pose)[side == \Pose.right].shoulder
                pose[keyPath: side].hand = Vector(-0.28 - shoulder.x, 0.53 - shoulder.y, 0.02 * sign)
                pose[keyPath: side].elbow = Vector(-1, 0.2)
                pose[keyPath: side].fingers = Vector(1, -0.3)
            }
            return pose
        case .overheadPress:
            var pose = P.standing()
            P.hands(&pose, Vector(0.12 - 0.1 * share, 0.05 + 0.48 * share, 0.08), elbow: Vector(0.4, -1, 0.7), fingers: Vector(0, 1))
            return pose
        case .lateralRaise:
            var pose = P.standing()
            pose.front = Vector(0.55, 0, 0.84)
            let angle = 0.12 + 1.42 * share
            let out = pose.front.cross(Vector(0, 1))
            for (side, sign) in sides {
                pose[keyPath: side].hand = out * (sign * sin(angle) * 0.53) + Vector(0, -cos(angle) * 0.53)
                pose[keyPath: side].elbow = -pose.front
                pose[keyPath: side].foot = Vector(0, -0.845) + out * (sign * 0.04)
                pose[keyPath: side].knee = pose.front
                pose[keyPath: side].toes = pose.front + Vector(0, -0.13)
            }
            return pose
        case .frontRaise:
            var pose = P.standing(lean: -0.02)
            let angle = 0.15 + 1.45 * share
            P.hands(&pose, Vector(sin(angle), -cos(angle)) * 0.54, elbow: Vector(0, -0.4, 1))
            return pose
        case .shrug:
            var pose = P.standing()
            // The shoulders have no joint of their own here, so the neck sinks between them instead.
            P.hands(&pose, Vector(0.05, -0.54 + 0.07 * share, 0.06), elbow: Vector(-1, 0, 0.4))
            pose.headTilt = -0.05 * share
            return pose
        case .uprightRow:
            var pose = P.standing()
            P.hands(&pose, Vector(0.13, -0.52 + 0.42 * share, -0.05), elbow: Vector(0.1, 0.8, 1), fingers: Vector(0, -1))
            return pose
        case .bentRow:
            var pose = P.hinged(0.72)
            P.hands(&pose, Vector(0.04 - 0.16 * share, -0.53 + 0.30 * share, 0.06), elbow: Vector(-0.6, 1, 0.3), fingers: Vector(0, -1))
            return pose
        case .seatedRow:
            var pose = P.seated(height: 0.3)
            pose.spine = Vector(0.22 - 0.26 * share, 1)
            P.plant(&pose, x: 0.6, width: 0.13, height: 0.24)
            P.hands(&pose, Vector(0.5 - 0.42 * share, -0.2 - 0.12 * share, -0.08), elbow: Vector(-1, -0.5, 0.15), fingers: Vector(1, 0.1))
            return pose
        case .pullUp:
            var pose = P.standing()
            pose.pelvis = Vector(0, 1.06 + 0.42 * share)
            pose.spine = Vector(-0.12 * share, 1)
            for (side, sign) in sides {
                let shoulder = Skeleton(pose)[side == \Pose.right].shoulder
                pose[keyPath: side].hand = Vector(0.0 - shoulder.x, 2.06 - shoulder.y, sign * 0.12)
                pose[keyPath: side].elbow = Vector(0.4, -0.5, 1 * sign)
                pose[keyPath: side].fingers = Vector(0.1, 1)
                pose[keyPath: side].foot = Vector(-0.12, -0.80)
                pose[keyPath: side].knee = Vector(1, 0)
                pose[keyPath: side].toes = Vector(0.3, -1)
            }
            return pose
        case .hangingLegRaise:
            var pose = P.standing()
            pose.pelvis = Vector(-0.06 * share, 1.08)
            let angle = 1.5 * share
            for (side, sign) in sides {
                let shoulder = Skeleton(pose)[side == \Pose.right].shoulder
                pose[keyPath: side].hand = Vector(-shoulder.x, 2.06 - shoulder.y, sign * 0.06)
                pose[keyPath: side].elbow = Vector(0, 0, sign)
                pose[keyPath: side].fingers = Vector(0.1, 1)
                pose[keyPath: side].foot = Vector(sin(angle), -cos(angle)) * 0.835
                pose[keyPath: side].knee = Vector(cos(angle), sin(angle))
                pose[keyPath: side].toes = Vector(sin(angle) + 0.2, 0.4 * share - cos(angle))
            }
            return pose
        case .pulldown:
            var pose = P.seated(height: 0.46, lean: -0.08 - 0.12 * share)
            P.hands(&pose, Vector(0.16 + 0.02 * share, 0.51 - 0.44 * share, 0.2 - 0.02 * share), elbow: Vector(-0.2, -1, 0.7), fingers: Vector(0.1, 1))
            return pose
        case .curl, .hammerCurl:
            var pose = P.standing()
            let angle = 0.12 + 2.2 * share
            // The upper arm stays put, so the wrist moves on a circle around the elbow.
            P.hands(&pose, Vector(0.02, -0.29, 0.01) + Vector(sin(angle), -cos(angle)) * 0.26, elbow: Vector(-1, -0.2))
            return pose
        case .wristCurl:
            var pose = P.seated(height: 0.46, lean: 0.55)
            P.hands(&pose, Vector(0.36, -0.36), elbow: Vector(-0.6, -1), fingers: Vector(1, -0.7 + 1.6 * share))
            return pose
        case .pushdown:
            var pose = P.standing(lean: 0.1)
            let angle = 1.85 - 1.75 * share
            P.hands(&pose, Vector(0.03, -0.29, -0.06) + Vector(sin(angle), -cos(angle)) * 0.26, elbow: Vector(-1, -0.2))
            return pose
        case .overheadExtension:
            var pose = P.standing()
            let angle = 2.2 * share
            P.hands(&pose, Vector(0.03, 0.29, -0.1) + Vector(-sin(angle), cos(angle)) * 0.255, elbow: Vector(1, 0.6, 0.2), fingers: Vector(-sin(angle), cos(angle)))
            return pose
        case .kickback:
            var pose = P.hinged(0.72)
            let angle = 0.1 + 1.35 * share
            let along = Vector(-0.96, -0.1)
            P.hands(&pose, along * 0.28 + Vector(-sin(angle), -cos(angle)) * 0.26, elbow: Vector(-0.4, 1))
            return pose
        case .crunch:
            var pose = P.onBack(height: 0.02)
            pose.spine = Vector(-1, 0.55 * share)
            pose.headTilt = -0.25 - 0.3 * share
            P.hands(&pose, Vector(-0.14, 0.12, -0.02), elbow: Vector(0.4, 0.3, 1))
            return pose
        case .legRaise:
            var pose = P.onBack(height: 0.02)
            let angle = 0.12 + 1.4 * share
            for (side, sign) in sides {
                pose[keyPath: side].foot = Vector(cos(angle), sin(angle), -0.04 * sign) * 0.84
                pose[keyPath: side].knee = Vector(-sin(angle), cos(angle))
                pose[keyPath: side].toes = Vector(cos(angle) - 0.3 * sin(angle), sin(angle) + 0.3 * cos(angle))
            }
            P.hands(&pose, Vector(0.52, -0.05, 0.08), elbow: Vector(0, 0.2, 1))
            return pose
        case .twist:
            var pose = P.seated(height: 0.02, lean: -0.62)
            P.plant(&pose, x: 0.5, width: 0.1, height: 0.16)
            let turn = sin(2 * .pi * moment)
            pose.shoulderRoll = 0.75 * turn
            for (side, sign) in sides {
                pose[keyPath: side].hand = Vector(0.3, -0.24, -0.16 * sign - 0.3 * turn)
                pose[keyPath: side].elbow = Vector(-0.2, -1, 0.5 * sign)
            }
            return pose
        case .sideBend:
            var pose = P.standing()
            pose.front = Vector(0.4, 0, 0.92)
            let out = pose.front.cross(Vector(0, 1))
            pose.spine = Vector(0, 1) + out * (0.42 * sin(2 * .pi * moment))
            for (side, sign) in sides {
                pose[keyPath: side].hand = Vector(0, -0.54) + out * (0.06 * sign)
                pose[keyPath: side].elbow = -pose.front
                pose[keyPath: side].foot = Vector(0, -0.845) + out * (sign * 0.06)
                pose[keyPath: side].knee = pose.front
                pose[keyPath: side].toes = pose.front + Vector(0, -0.13)
            }
            return pose
        case .reverseFly:
            var pose = P.hinged(0.8)
            let angle = 0.1 + 1.4 * share
            P.hands(&pose, Vector(0.03, -0.52 * cos(angle), 0.52 * sin(angle) - 0.03), elbow: Vector(-0.6, 0.8), fingers: Vector(0, -1, 0.4))
            return pose
        case .backExtension:
            var pose = P.plank(height: 0.1)
            pose.pelvis = Vector(-0.12, 0.12)
            pose.spine = Vector(1, 0.02 + 0.3 * share)
            pose.headTilt = 0.2
            for (side, _) in sides {
                pose[keyPath: side].foot = Vector(-0.845, 0.0 + 0.2 * share)
                pose[keyPath: side].toes = Vector(-1, 0.1)
            }
            P.hands(&pose, Vector(0.52, 0.02 + 0.12 * share, 0.03), elbow: Vector(0, 0.3, 1))
            return pose
        case .sidePlank:
            var pose = P.plank(height: 0.36)
            // Chest to the viewer, on the left forearm.
            pose.front = Vector(0, 0, 1)
            pose.headTilt = 0
            pose.pelvis.y += 0.12 - 0.12 * share
            pose.spine = Vector(1, 0.12 + 0.16 * share)
            for (side, sign) in sides {
                pose[keyPath: side].foot = Vector(-0.82, 0.06 + 0.02 * sign - pose.pelvis.y + 0.05)
                pose[keyPath: side].knee = Vector(0, 0, 1)
                pose[keyPath: side].toes = Vector(-0.2, 0, 1)
            }
            let shoulder = Skeleton(pose).left.shoulder
            pose.left.hand = Vector(0.06, 0.05 - shoulder.y, 0.24)
            pose.left.elbow = Vector(0, -1, -0.4)
            pose.right.hand = Vector(-0.44, -0.02, 0.06)
            pose.right.elbow = Vector(0.2, 1)
            return pose
        case .bicycleCrunch:
            var pose = P.onBack(height: 0.02)
            pose.spine = Vector(-1, 0.42)
            pose.headTilt = -0.5
            let turn = cos(2 * .pi * moment)
            pose.shoulderRoll = 0.5 * turn
            for (side, sign) in sides {
                let drawn = (1 + turn * sign) / 2
                pose[keyPath: side].foot = Vector(0.8, 0.2).mixed(with: Vector(0.18, 0.26), drawn)
                pose[keyPath: side].knee = Vector(-0.6, 1)
                pose[keyPath: side].toes = Vector(1, 0.3)
            }
            P.hands(&pose, Vector(-0.14, 0.12, -0.02), elbow: Vector(0.4, 0.3, 1))
            return pose
        case .run:
            var pose = P.standing(lean: 0.1)
            pose.pelvis.y = 0.88 + 0.03 * sin(4 * .pi * moment)
            let stride = Track3(
                (0, Vector(0.26, -0.79)), (0.18, Vector(0.0, -0.83)), (0.38, Vector(-0.36, -0.74)), (0.55, Vector(-0.44, -0.44)),
                (0.75, Vector(0.05, -0.45)), (0.9, Vector(0.32, -0.62)))
            for (side, sign) in sides {
                let phase = moment + (sign > 0 ? 0 : 0.5)
                pose[keyPath: side].foot = stride[phase]
                pose[keyPath: side].knee = Vector(1, 0.2)
                pose[keyPath: side].toes = Vector(1, -0.1 - 1.2 * bump(phase.truncatingRemainder(dividingBy: 1), 0.2, 0.85))
                let arm = cos(2 * .pi * (phase - 0.05))
                pose[keyPath: side].hand = Vector(0.12 - 0.24 * arm, -0.28 - 0.06 * arm, -0.03 * sign)
                pose[keyPath: side].elbow = Vector(-1, -0.4)
            }
            return pose
        case .clean, .snatch:
            // Out of the hinge first, then up with the arms.
            let up = min(1, share * 1.7), pull = progress(share, 0.42, 1)
            var pose = P.hinged(0.95 * (1 - up))
            let low = Vector(0.12, -0.52, 0.06)
            let chest = Vector(0.2, -0.04, 0.02)
            let top = Vector(0.02, 0.53, 0.08)
            let path =
                self == .clean
                ? low.mixed(with: chest, pull) : pull < 0.5 ? low.mixed(with: chest, pull * 2) : chest.mixed(with: top, pull * 2 - 1)
            P.hands(&pose, path, elbow: Vector(0.2, -0.2 + 0.6 * bump(pull, 0, 1), 1), fingers: Vector(0.1, pull > 0.5 ? 1 : -1))
            return pose
        case .thruster:
            var pose = StrengthPattern.frontSquat.pose(moment, .bar)
            let low = Vector(0.2, -0.02, 0.04)
            P.hands(&pose, Vector(0.02, 0.53, 0.08).mixed(with: low, progress(share, 0, 0.45)), elbow: Vector(0.4, -1, 0.6), fingers: Vector(0, 1))
            return pose
        case .hipAbduction, .hipExtension:
            var pose = P.standing()
            let isOut = self == .hipAbduction
            if isOut { pose.front = Vector(0.55, 0, 0.84) }
            let out = isOut ? pose.front.cross(Vector(0, 1)) : Vector(-1, 0)
            let angle = 0.75 * share
            pose.right.foot = (out * sin(angle) + Vector(0, -cos(angle))) * 0.84
            pose.right.knee = pose.front
            pose.right.toes = pose.front + Vector(0, -0.2)
            pose.left.foot = Vector(0, -0.84)
            pose.left.knee = pose.front
            pose.left.toes = pose.front + Vector(0, -0.13)
            if !isOut { pose.spine = Vector(0.02 + 0.2 * share, 1) }
            for (side, sign) in sides {
                pose[keyPath: side].hand = Vector(0, -0.36) + pose.front * 0.08 + (isOut ? out * (0.02 * sign) : Vector(0, 0, 0.02 * sign))
                pose[keyPath: side].elbow = (isOut ? out * sign : Vector(0, 0, sign)) - pose.front * 0.4
            }
            return pose
        case .rollout:
            var pose = Pose()
            pose.pelvis = Vector(-0.36 + 0.34 * share, 0.50 - 0.16 * share)
            pose.spine = Vector(0.8 + 0.2 * share, 0.42 - 0.34 * share)
            pose.front = Vector(0.4, -1)
            for (side, sign) in sides {
                pose[keyPath: side].foot = Vector(-0.80, 0.07) - Vector(pose.pelvis.x, pose.pelvis.y)
                pose[keyPath: side].knee = Vector(0.3, -1)
                pose[keyPath: side].toes = Vector(-1, -0.2)
                let shoulder = Skeleton(pose)[side == \Pose.right].shoulder
                pose[keyPath: side].hand = Vector(0.24 + 0.72 * share - shoulder.x, 0.1 - shoulder.y, -0.1 * sign)
                pose[keyPath: side].elbow = Vector(0, 0.3, sign)
            }
            return pose
        case .straightArmPulldown:
            var pose = P.standing(lean: 0.22)
            let angle = 2.1 - 1.9 * share
            P.hands(&pose, Vector(sin(angle), -cos(angle), -0.1) * 0.53, elbow: Vector(0, 0.2, 1))
            return pose
        case .barDip:
            var pose = Pose()
            pose.pelvis = Vector(-0.05, 1.03 - 0.27 * share)
            pose.spine = Vector(0.06 + 0.22 * share, 1)
            pose.front = Vector(1, 0)
            for (side, sign) in sides {
                let shoulder = Skeleton(pose)[side == \Pose.right].shoulder
                pose[keyPath: side].hand = Vector(0.02 - shoulder.x, 1.05 - shoulder.y, 0.27 * sign - shoulder.z)
                pose[keyPath: side].elbow = Vector(-1, 0.2, 0.2 * sign)
                pose[keyPath: side].fingers = Vector(0.6, -0.8)
                pose[keyPath: side].foot = Vector(-0.3, -0.62)
                pose[keyPath: side].knee = Vector(1, -0.3)
                pose[keyPath: side].toes = Vector(-0.8, -0.6)
            }
            return pose
        case .invertedRow:
            var pose = Pose()
            let heels = Vector(1.0, 0.09)
            let slope = Vector(-1, 0.24 + 0.32 * share).unit
            pose.pelvis = heels + slope * 0.86
            pose.spine = slope
            pose.front = Vector(slope.y, -slope.x)
            for (side, sign) in sides {
                pose[keyPath: side].foot = -slope * 0.845
                pose[keyPath: side].knee = Vector(0, 1)
                pose[keyPath: side].toes = Vector(0.5, 1)
                let shoulder = Skeleton(pose)[side == \Pose.right].shoulder
                pose[keyPath: side].hand = Vector(-0.24 - shoulder.x, 0.94 - shoulder.y, 0.12 * sign)
                pose[keyPath: side].elbow = Vector(0.2, -1, 0.7 * sign)
                pose[keyPath: side].fingers = Vector(0, 1)
            }
            // The bar of the picture is in the middle.
            pose.pelvis.x += 0.24
            return pose
        case .chestPress:
            var pose = P.seated(height: 0.46, lean: -0.08)
            P.hands(&pose, Vector(0.52 - 0.38 * share, -0.08 - 0.04 * share, 0.12), elbow: Vector(-0.6, -0.5, 1), fingers: Vector(0.3, 1))
            return pose
        case .stepUp:
            var pose = P.standing(lean: 0.2)
            let shift = progress(share, 0, 0.35), rise = progress(share, 0.2, 1)
            pose.pelvis = Vector(-0.02 + 0.40 * (0.4 * shift + 0.6 * rise), 0.86 + 0.40 * rise)
            pose.spine = Vector(0.26 - 0.22 * rise, 1)
            let other = progress(share, 0.3, 1)
            for (side, sign) in sides {
                let place = sign > 0 ? Vector(0.40, 0.42) : Vector(-0.12, 0.06).mixed(with: Vector(0.36, 0.42), other) + Vector(0, 0.06 * bump(other, 0, 1))
                pose[keyPath: side].foot = place - Vector(pose.pelvis.x, pose.pelvis.y)
                pose[keyPath: side].knee = Vector(1, 0.1)
                pose[keyPath: side].toes = Vector(1, -0.13)
            }
            return pose
        case .jumpingJack:
            var pose = P.standing()
            pose.front = Vector(0.4, 0, 0.92)
            pose.pelvis.y = 0.88 + 0.07 * bump(moment, 0, 0.5) + 0.07 * bump(moment, 0.5, 1) - 0.06 * share
            let out = pose.front.cross(Vector(0, 1))
            let angle = 0.2 + 2.6 * share
            for (side, sign) in sides {
                pose[keyPath: side].hand = out * (sign * sin(angle) * 0.53) + Vector(0, -cos(angle) * 0.53)
                pose[keyPath: side].elbow = -pose.front + Vector(0, 0.2)
                pose[keyPath: side].foot = Vector(0, -0.83 + 0.06 * share) + out * (sign * (0.02 + 0.28 * share))
                pose[keyPath: side].knee = pose.front
                pose[keyPath: side].toes = pose.front + Vector(0, -0.2)
            }
            return pose
        }
    }
}

extension Skeleton {
    fileprivate subscript(isRight: Bool) -> Side { isRight ? right : left }
}
