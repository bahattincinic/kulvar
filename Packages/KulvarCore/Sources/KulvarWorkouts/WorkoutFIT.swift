import Foundation
import KulvarFIT
import KulvarModel

/// The FIT file a Garmin watch takes from its NewFiles folder: a list of steps, in the order they are done.
public enum WorkoutFIT {
    private enum Message {
        static let file: UInt16 = 0
        static let workout: UInt16 = 26
        static let step: UInt16 = 27
    }

    public static func supports(_ workout: Workout) -> Bool { sportCode(workout.sport) != nil && !workout.blocks.isEmpty }

    /// Nil when there are no steps, or for a sport without them.
    public static func data(for workout: Workout) -> Data? {
        guard supports(workout), let sport = sportCode(workout.sport) else { return nil }
        let steps = encoded(workout)
        var body = Data()
        body.define(0, Message.file, [(0, 1, 0x00), (1, 2, 0x84), (2, 2, 0x84), (3, 4, 0x8C), (4, 4, 0x86)])
        body.append(0)
        body.append(5)
        // 255 is the number for makers who have none.
        body.put(UInt16(255), nil)
        body.put(UInt16(0), nil)
        // The watch tells files apart by this number and the time.
        let id = workout.id.uuid
        body.put(UInt32(id.0) << 24 | UInt32(id.1) << 16 | UInt32(id.2) << 8 | UInt32(id.3) | 1, nil)
        body.put(workout.changed)

        body.define(1, Message.workout, [(4, 1, 0x00), (11, 1, 0x00), (6, 2, 0x84), (14, 2, 0x84), (8, 32, 0x07)])
        body.append(1)
        body.append(sport.0)
        body.append(sport.1)
        body.put(UInt16(steps.count), nil)
        body.put(workout.poolLength.flatMap { UInt16(fitting: $0 * 100) }, .max)
        body.put(text: workout.title, size: 32)

        body.define(
            2, Message.step,
            [
                (254, 2, 0x84), (1, 1, 0x00), (2, 4, 0x86), (3, 1, 0x00), (4, 4, 0x86), (5, 4, 0x86), (6, 4, 0x86), (7, 1, 0x00),
                (8, 48, 0x07),
            ])
        for (index, step) in steps.enumerated() {
            body.append(2)
            body.put(UInt16(index), nil)
            body.append(step.durationType)
            body.put(step.duration, .max)
            body.append(step.targetType)
            body.put(step.target, .max)
            body.put(step.low, .max)
            body.put(step.high, .max)
            body.append(step.intensity)
            body.put(text: step.note, size: 48)
        }
        return FITWriter.file(around: body)
    }

    private struct Encoded {
        var durationType: UInt8 = 5
        var duration: UInt32?
        var targetType: UInt8 = 2
        var target: UInt32?
        var low: UInt32?
        var high: UInt32?
        var intensity: UInt8 = 0xFF
        var note = ""
    }

    private static func encoded(_ workout: Workout) -> [Encoded] {
        var result: [Encoded] = []
        for block in workout.blocks {
            let first = result.count
            for step in block.steps {
                var item = Encoded()
                switch step.length {
                case .time(let seconds): (item.durationType, item.duration) = (0, UInt32(fitting: seconds * 1000))
                case .distance(let metres): (item.durationType, item.duration) = (1, UInt32(fitting: metres * 100))
                case .open: item.durationType = 5
                }
                // Target 0 says that the two numbers after it are the range.
                switch step.target {
                case .none: break
                case .power(let low, let high):
                    (item.targetType, item.target) = (4, 0)
                    (item.low, item.high) = (UInt32(fitting: low * 100), UInt32(fitting: high * 100))
                case .heartRate(let low, let high):
                    // Up to 100 is a share of the maximum, so beats start above it.
                    (item.targetType, item.target) = (1, 0)
                    (item.low, item.high) = (UInt32(fitting: low + 100), UInt32(fitting: high + 100))
                case .speed(let low, let high):
                    (item.targetType, item.target) = (0, 0)
                    (item.low, item.high) = (UInt32(fitting: low * 1000), UInt32(fitting: high * 1000))
                }
                item.intensity =
                    switch step.kind {
                    case .work: 0
                    case .rest: 1
                    case .warmUp: 2
                    case .coolDown: 3
                    case .recovery: 4
                    }
                let drill = step.drill.flatMap { DrillLibrary[$0]?.name.en }
                item.note = [drill, step.note.isEmpty ? nil : step.note].compactMap { $0 }.joined(separator: ". ")
                result.append(item)
            }
            if block.repeats > 1, !block.steps.isEmpty {
                // Goes back to the first step until the block was done this many times.
                var jump = Encoded()
                (jump.durationType, jump.duration, jump.target) = (6, UInt32(first), UInt32(block.repeats))
                jump.targetType = 0xFF
                result.append(jump)
            }
        }
        return result
    }

    /// Sport and sub-sport.
    private static func sportCode(_ sport: Sport) -> (UInt8, UInt8)? {
        switch sport {
        case .run: (1, 0)
        case .ride: (2, 0)
        case .swim: (5, 17)
        case .walk: (11, 0)
        default: nil
        }
    }

    /// Nil when the file holds something else, such as an activity.
    public static func workout(from data: Data) -> Workout? {
        var reader = FITReader(data)
        guard let messages = try? reader.messages(), let head = messages.first(where: { $0.number == Message.workout })
        else { return nil }
        let sport: Sport =
            switch head.fields[4] {
            case 1: .run
            case 2: .ride
            case 5: .swim
            case 11: .walk
            default: .other
            }
        var blocks: [Workout.Block] = []
        /// The number each block's first step has in the file.
        var starts: [Int] = []
        for (index, message) in messages.filter({ $0.number == Message.step }).enumerated() {
            let fields = message.fields
            if fields[1] == 6 {
                guard let back = fields[2].map({ Int($0) }), let from = starts.firstIndex(where: { $0 >= back }) else { continue }
                let steps = blocks[from...].flatMap { block in (0..<block.repeats).flatMap { _ in block.steps } }
                blocks.removeSubrange(from...)
                starts.removeSubrange(from...)
                blocks.append(Workout.Block(repeats: Int(fields[4] ?? 1), steps: steps))
                starts.append(back)
                continue
            }
            blocks.append(Workout.Block(steps: [step(fields, note: message.texts[8] ?? message.texts[0] ?? "")]))
            starts.append(index)
        }
        guard !blocks.isEmpty else { return nil }
        return Workout(
            title: head.texts[8] ?? "", sport: sport, blocks: blocks, poolLength: head.fields[14].map { $0 / 100 })
    }

    private static func step(_ fields: [UInt8: Double], note: String) -> Workout.Step {
        let length: Workout.Length =
            switch (fields[1], fields[2]) {
            case (0, let value?): .time(value / 1000)
            case (1, let value?): .distance(value / 100)
            default: .open
            }
        var target = Workout.Target.none
        if let low = fields[5], let high = fields[6], (fields[4] ?? 0) == 0 {
            switch fields[3] {
            case 0: target = .speed(low / 1000, high / 1000)
            case 1 where low > 100: target = .heartRate(low - 100, high - 100)
            // Above 1000 the numbers are watts, which mean nothing without the threshold they were made for.
            case 4 where high <= 1000: target = .power(low / 100, high / 100)
            default: break
            }
        }
        let kind: Workout.Kind =
            switch fields[7] {
            case 1: .rest
            case 2: .warmUp
            case 3: .coolDown
            case 4: .recovery
            default: .work
            }
        return Workout.Step(kind, length, target, note: note)
    }
}

extension Data {
    /// A text of fixed size that ends with a zero and is never cut inside a letter.
    fileprivate mutating func put(text: String, size: Int) {
        var bytes: [UInt8] = []
        for character in text {
            let next = Array(String(character).utf8)
            guard bytes.count + next.count < size else { break }
            bytes += next
        }
        append(contentsOf: bytes + Array(repeating: 0, count: size - bytes.count))
    }
}
