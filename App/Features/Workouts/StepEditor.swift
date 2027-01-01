import KulvarModel
import KulvarWorkouts
import SwiftUI

/// One step: what it is, how long, and how hard.
struct StepEditor: View {
    @Binding var step: Workout.Step
    var sport: Sport
    var poolLength: Double?
    var chooseDrill: () -> Void
    var delete: () -> Void
    @Environment(PersonalDataStore.self) private var personal

    private enum Measure: Hashable { case time, distance, open }
    private enum Aim: Hashable { case none, power, heartRate, speed }

    var body: some View {
        Form {
            Section {
                Picker("Kind", selection: $step.kind) { ForEach(Workout.Kind.allCases, id: \.self) { Text($0.title).tag($0) } }
                Picker("Measured by", selection: measure) {
                    Text("Time").tag(Measure.time)
                    if step.kind != .rest { Text("Distance").tag(Measure.distance) }
                    Text("Until you press lap").tag(Measure.open)
                }
                switch step.length {
                case .time(let seconds):
                    Ladder(
                        title: "Time",
                        value: Binding {
                            seconds
                        } set: {
                            step.length = .time($0)
                        }, step: timeStep, range: 5...21_600
                    ) {
                        Workout.Length.time($0)
                    }
                case .distance(let metres):
                    Ladder(
                        title: "Distance",
                        value: Binding {
                            metres
                        } set: {
                            step.length = .distance($0)
                        }, step: distanceStep, range: 25...300_000
                    ) {
                        Workout.Length.distance($0).text(sport)
                    }
                case .open: EmptyView()
                }
            }
            if step.kind != .rest {
                Section {
                    Picker("How hard", selection: aim) {
                        Text("By feel").tag(Aim.none)
                        if sport == .ride { Text("Power").tag(Aim.power) }
                        Text(sport == .ride ? "Speed" : "Pace").tag(Aim.speed)
                        if sport != .swim { Text("Heart rate").tag(Aim.heartRate) }
                    }
                    limits
                } footer: {
                    if sport == .ride, case .power = step.target {
                        Text(personal.workouts.athlete.ftp.map { "Shares of your FTP, \(Format.whole($0)) W." } ?? "Shares of your FTP. Set it on the workout's page to see watts.")
                    }
                }
            }
            if sport == .swim, step.kind != .rest {
                Section {
                    if let drill = step.drill.flatMap({ DrillLibrary[$0] }) {
                        if let motion = SwimMotions[drill.id] {
                            MotionView(motion: motion).frame(height: 150).listRowInsets(EdgeInsets())
                        }
                        Text(drill.name.local).fontWeight(.semibold)
                        Button("Remove drill", role: .destructive) { step.drill = nil }
                    }
                    Button(step.drill == nil ? "Choose a drill" : "Choose another drill", action: chooseDrill).accessibilityIdentifier("choose-drill")
                }
            }
            Section {
                TextField("Note", text: $step.note, axis: .vertical)
                Button("Delete step", role: .destructive, action: delete)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(step.kind.title))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var measure: Binding<Measure> {
        Binding {
            switch step.length {
            case .time: .time
            case .distance: .distance
            case .open: .open
            }
        } set: {
            step.length =
                switch $0 {
                case .time: .time(step.kind == .rest ? 20 : 300)
                case .distance: .distance(sport == .swim ? 100 : sport == .ride ? 5000 : 1000)
                case .open: .open
                }
        }
    }

    private var aim: Binding<Aim> {
        Binding {
            switch step.target {
            case .none: .none
            case .power: .power
            case .heartRate: .heartRate
            case .speed: .speed
            }
        } set: {
            let athlete = personal.workouts.athlete
            step.target =
                switch $0 {
                case .none: .none
                case .power: .power(0.88, 0.94)
                case .heartRate: .heartRate(140, 150)
                case .speed:
                    switch sport {
                    case .run: .speed(1000 / (1000 / athlete.runThreshold + 10), athlete.runThreshold)
                    case .swim: .speed(100 / (100 / athlete.swimThreshold + 5), athlete.swimThreshold)
                    default: .speed(28 / 3.6, 32 / 3.6)
                    }
                }
        }
    }

    @ViewBuilder private var limits: some View {
        switch step.target {
        case .none: EmptyView()
        case .power(let low, let high):
            Ladder(
                title: "From",
                value: Binding {
                    low * 100
                } set: {
                    step.target = .power($0 / 100, max($0 / 100, high))
                }, step: { _ in 1 }, range: 20...250
            ) { "\(Format.whole($0))%" }
            Ladder(
                title: "To",
                value: Binding {
                    high * 100
                } set: {
                    step.target = .power(min($0 / 100, low), $0 / 100)
                }, step: { _ in 1 }, range: 20...250
            ) { "\(Format.whole($0))%" }
        case .heartRate(let low, let high):
            Ladder(
                title: "From",
                value: Binding {
                    low
                } set: {
                    step.target = .heartRate($0, max($0, high))
                }, step: { _ in 1 }, range: 60...230
            ) { "\(Format.whole($0)) bpm" }
            Ladder(
                title: "To",
                value: Binding {
                    high
                } set: {
                    step.target = .heartRate(min($0, low), $0)
                }, step: { _ in 1 }, range: 60...230
            ) { "\(Format.whole($0)) bpm" }
        case .speed(let low, let high):
            if sport == .ride {
                Ladder(
                    title: "From",
                    value: Binding {
                        low * 3.6
                    } set: {
                        step.target = .speed($0 / 3.6, max($0 / 3.6, high))
                    }, step: { _ in 1 }, range: 5...90
                ) { "\(Format.whole($0)) km/h" }
                Ladder(
                    title: "To",
                    value: Binding {
                        high * 3.6
                    } set: {
                        step.target = .speed(min($0 / 3.6, low), $0 / 3.6)
                    }, step: { _ in 1 }, range: 5...90
                ) { "\(Format.whole($0)) km/h" }
            } else {
                // In seconds for each kilometre or 100 metres, so the faster end is the smaller number.
                let unit = sport == .swim ? 100.0 : 1000
                let pace = { (value: Double) in "\(Format.clock(value)) \(Format.effortUnit(sport))" }
                Ladder(
                    title: "Fastest",
                    value: Binding {
                        (unit / high).rounded()
                    } set: {
                        step.target = .speed(min(low, unit / $0), unit / $0)
                    }, step: { _ in 1 }, range: sport == .swim ? 45...300 : 140...900, label: pace)
                Ladder(
                    title: "Slowest",
                    value: Binding {
                        (unit / low).rounded()
                    } set: {
                        step.target = .speed(unit / $0, max(high, unit / $0))
                    }, step: { _ in 1 }, range: sport == .swim ? 45...300 : 140...900, label: pace)
            }
        }
    }

    private func timeStep(_ value: Double) -> Double { value < 60 ? 5 : value < 300 ? 15 : value < 1200 ? 60 : 300 }

    private func distanceStep(_ value: Double) -> Double {
        if sport == .swim { return poolLength ?? 50 }
        return value < 1000 ? 100 : value < 5000 ? 500 : 1000
    }
}

/// A stepper whose steps grow with the value, so that a minute and an hour are both a few taps away.
private struct Ladder: View {
    var title: LocalizedStringResource
    @Binding var value: Double
    var step: (Double) -> Double
    var range: ClosedRange<Double>
    var label: (Double) -> String

    var body: some View {
        Stepper {
            HStack {
                Text(title)
                Spacer()
                Text(label(value)).fontWeight(.semibold).monospacedDigit()
            }
        } onIncrement: {
            let size = step(value)
            value = min(range.upperBound, ((value / size).rounded(.down) + 1) * size)
        } onDecrement: {
            let size = step(value - 0.001)
            value = max(range.lowerBound, ((value / size).rounded(.up) - 1) * size)
        }
    }
}
