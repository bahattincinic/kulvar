import Foundation

/// The pieces swimming drills are put together from. Everyone swims to the right, with the surface at height 0.
enum Swim {
    /// Hand positions relative to the shoulder for one freestyle stroke that starts with the entry.
    static let stroke = Track3(
        (0.00, Vector(0.53, -0.03)), (0.12, Vector(0.52, -0.16)), (0.25, Vector(0.34, -0.38)), (0.38, Vector(0.02, -0.46)),
        (0.52, Vector(-0.36, -0.30)), (0.62, Vector(-0.47, -0.02)), (0.74, Vector(-0.22, 0.06)), (0.87, Vector(0.22, 0.10)))
    static let ahead = Vector(0.548, -0.02)
    static let atSide = Vector(-0.54, -0.03)

    static func prone(depth: Double = -0.06) -> Pose {
        var pose = Pose()
        pose.pelvis = Vector(0, depth)
        pose.spine = Vector(1, 0.02)
        pose.front = Vector(0, -1)
        // Looking at the bottom, a little ahead.
        pose.headTilt = 0.12
        for side in [\Pose.left, \Pose.right] {
            pose[keyPath: side].elbow = Vector(0, 1, side == \Pose.right ? 0.5 : -0.5)
            pose[keyPath: side].knee = Vector(0, -1)
            pose[keyPath: side].toes = Vector(-1, -0.12)
            pose[keyPath: side].hand = ahead
        }
        return pose
    }

    /// Six kicks for every round of `beats` 3, legs in turn.
    static func flutter(_ pose: inout Pose, _ moment: Double, beats: Double = 3, height: Double = 0.13) {
        let angle = moment * beats * 2 * .pi
        for (side, sign) in [(\Pose.right, 1.0), (\Pose.left, -1.0)] {
            let lift = sin(angle) * sign
            // The knee gives on the way down and is straight on the way up.
            let bend = max(0, cos(angle) * sign) * 0.035
            pose[keyPath: side].foot = Vector(-0.846 + bend, lift * height - 0.02)
            pose[keyPath: side].toes = Vector(-1, -0.15 + cos(angle) * sign * 0.35)
        }
    }

    /// Both arms in turn, with the roll that goes with them. `gap` is how far the left arm is behind: 0.5 when opposed.
    static func freestyle(_ moment: Double, breathes: Bool = true, roll: Double = 0.62) -> Pose {
        var pose = prone()
        pose.right.hand = stroke[moment]
        pose.left.hand = stroke[moment + 0.5]
        // The side whose arm reaches ahead is the one that is down.
        let turn = cos(2 * .pi * (moment - 0.12))
        pose.shoulderRoll = turn * roll
        pose.hipRoll = turn * roll * 0.7
        if breathes { breathe(&pose, max(0, cos(2 * .pi * (moment - 0.66)))) }
        flutter(&pose, moment)
        return pose
    }

    /// Turns the head towards the viewer. `share` 1 has the mouth out of the water.
    static func breathe(_ pose: inout Pose, _ share: Double) { pose.headTurn += pow(share, 1.5) * -1.15 }
}

public enum SwimMotions {
    public static let freestyle = Motion(seconds: 2.4, isInWater: true) { Swim.freestyle($0) }

    static let catchUp = Motion(seconds: 3.6, isInWater: true) { moment in
        var pose = Swim.prone()
        // One arm does its whole stroke in its half of the round and waits ahead in the other.
        let right = min(moment * 2, 1), left = max(moment * 2 - 1, 0)
        pose.right.hand = Swim.stroke[right]
        pose.left.hand = Swim.stroke[left]
        let turn = sin(2 * .pi * moment)
        pose.shoulderRoll = -turn * 0.6
        pose.hipRoll = -turn * 0.45
        if moment < 0.5 { Swim.breathe(&pose, max(0, sin(2 * .pi * moment) - 0.1)) }
        Swim.flutter(&pose, moment, beats: 5)
        return pose
    }

    static let sideKick = Motion(seconds: 3, isInWater: true) { moment in
        var pose = Swim.prone(depth: -0.08)
        pose.shoulderRoll = -1.35
        pose.hipRoll = -1.35
        pose.right.hand = Swim.atSide
        pose.left.hand = Swim.ahead
        Swim.flutter(&pose, moment, beats: 4)
        return pose
    }
}
