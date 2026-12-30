import Foundation

public enum StrengthMotions {
    public static let squat = Motion(seconds: 3) { moment in
        let down = swing(moment)
        var pose = Pose()
        let hips = Vector(-0.30 * down, 0.90 - 0.46 * down)
        pose.pelvis = hips
        pose.spine = Vector(0.12 + 0.62 * down, 1)
        pose.front = Vector(1, 0)
        pose.headTilt = -0.05 - 0.35 * down
        for (side, sign) in [(\Pose.right, 1.0), (\Pose.left, -1.0)] {
            // The feet stay where they are while the hips travel.
            pose[keyPath: side].foot = Vector(0.02, 0.06, sign * 0.17) - hips - Vector(0, 0, sign * 0.095)
            pose[keyPath: side].knee = Vector(1, 0.1, sign * 0.35)
            pose[keyPath: side].toes = Vector(1, -0.12, sign * 0.3)
            // Holding a bar on the shoulders.
            pose[keyPath: side].hand = Vector(-0.02, 0.06, sign * 0.22)
            pose[keyPath: side].elbow = Vector(-0.5, -1, sign * 0.2)
            pose[keyPath: side].fingers = Vector(0.4, 1)
        }
        return pose
    }

    public static let curl = Motion(seconds: 2.6) { moment in
        let up = swing(moment)
        var pose = Pose()
        pose.pelvis = Vector(0, 0.90)
        pose.spine = Vector(0.02, 1)
        pose.front = Vector(1, 0)
        for (side, sign) in [(\Pose.right, 1.0), (\Pose.left, -1.0)] {
            pose[keyPath: side].foot = Vector(0, 0.06, sign * 0.12) - pose.pelvis - Vector(0, 0, sign * 0.095)
            pose[keyPath: side].knee = Vector(1, 0)
            pose[keyPath: side].toes = Vector(1, -0.12, sign * 0.15)
            let angle = 0.12 + up * 2.25
            // The upper arm stays put, so the wrist moves on a circle around the elbow.
            pose[keyPath: side].hand = Vector(0.02, -0.29) + Vector(sin(angle), -cos(angle)) * 0.26
            pose[keyPath: side].elbow = Vector(-1, -0.2)
        }
        return pose
    }
}
