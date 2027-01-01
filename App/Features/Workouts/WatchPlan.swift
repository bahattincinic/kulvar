#if os(iOS)
    import HealthKit
    import KulvarModel
    import KulvarWorkouts
    import WorkoutKit

    extension Workout {
        func plan(for athlete: Athlete) -> WorkoutPlan {
            let location: HKWorkoutSessionLocationType = sport == .swim ? (poolLength == nil ? .outdoor : .indoor) : sport == .strength ? .indoor : .outdoor
            let activity: HKWorkoutActivityType =
                switch sport {
                case .swim: .swimming
                case .ride: .cycling
                case .strength: .traditionalStrengthTraining
                default: .running
                }
            func goal(_ length: Length) -> WorkoutGoal {
                let goal: WorkoutGoal =
                    switch length {
                    case .time(let seconds): .time(seconds, .seconds)
                    case .distance(let metres): .distance(metres, .meters)
                    case .open: .open
                    }
                return CustomWorkout.supportsGoal(goal, activity: activity, location: location) ? goal : .open
            }
            func alert(_ target: Target) -> (any WorkoutAlert)? {
                let alert: (any WorkoutAlert)? =
                    switch target {
                    case .none: nil
                    case .power(let low, let high):
                        athlete.ftp.map { PowerRangeAlert(target: Measurement(value: low * $0, unit: .watts)...Measurement(value: high * $0, unit: .watts)) }
                    case .heartRate(let low, let high):
                        HeartRateRangeAlert(target: Measurement(value: low / 60, unit: .hertz)...Measurement(value: high / 60, unit: .hertz))
                    case .speed(let low, let high):
                        SpeedRangeAlert(
                            target: Measurement(value: low, unit: .metersPerSecond)...Measurement(value: high, unit: .metersPerSecond), metric: .current)
                    }
                return alert.flatMap { CustomWorkout.supportsAlert($0, activity: activity, location: location) ? $0 : nil }
            }
            func step(_ step: Step) -> WorkoutStep {
                let name = step.drill.flatMap { DrillLibrary[$0]?.name.local } ?? (step.note.isEmpty ? nil : step.note)
                return WorkoutStep(goal: goal(step.length), alert: alert(step.target), displayName: name)
            }
            func only(_ kind: Kind, _ block: Block?) -> Step? {
                guard let block, block.repeats == 1, block.steps.count == 1, block.steps[0].kind == kind else { return nil }
                return block.steps[0]
            }
            var middle = blocks
            let first = only(.warmUp, middle.first)
            if first != nil { middle.removeFirst() }
            let last = only(.coolDown, middle.last)
            if last != nil { middle.removeLast() }
            var intervals = middle.map { block in
                IntervalBlock(steps: block.steps.map { IntervalStep($0.kind == .rest || $0.kind == .recovery ? .recovery : .work, step: step($0)) }, iterations: block.repeats)
            }
            intervals += exercises.map { planned in
                let name =
                    "\(ExerciseLibrary[planned.exercise]?.name ?? "") · \([planned.amount.text, planned.weight.map(Format.weight)].compactMap { $0 }.joined(separator: " · "))"
                let length: Length = if case .seconds(let seconds) = planned.amount { .time(seconds) } else { .open }
                return IntervalBlock(
                    steps: [
                        IntervalStep(.work, step: WorkoutStep(goal: goal(length), displayName: name)),
                        IntervalStep(.recovery, step: WorkoutStep(goal: goal(.time(max(planned.rest, 1))))),
                    ], iterations: planned.sets)
            }
            return WorkoutPlan(
                .custom(
                    CustomWorkout(
                        activity: activity, location: location, displayName: title, warmup: first.map(step), blocks: intervals, cooldown: last.map(step))),
                id: id)
        }
    }
#endif
