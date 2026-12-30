import AudioToolbox
import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

/// Shows the player over everything on an iPhone and iPad, and in a sheet on a Mac.
struct PlayerCover: ViewModifier {
    @Binding var workout: Workout?

    func body(content: Content) -> some View {
        #if os(iOS)
            content.fullScreenCover(item: $workout) { PlayerView(workout: $0) }
        #else
            content.sheet(item: $workout) { PlayerView(workout: $0).frame(width: 760, height: 720) }
        #endif
    }
}

/// Goes along with a session: what to do now as a moving figure, the clock for the rest, and what comes next.
/// Made to be read from a bench or the edge of a pool, with wet or tired hands.
struct PlayerView: View {
    private struct Load: Equatable {
        var weight: Double?
        var repetitions: Int?
    }

    var workout: Workout
    @State private var player: Player
    /// What is lifted now, by exercise. It starts from the last time.
    @State private var loads: [String: Load] = [:]
    @State private var asksToLeave = false
    @State private var rang = 0
    @State private var isShowingHelp = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isWideLayout) private var isWide

    init(workout: Workout) {
        self.workout = workout
        _player = State(initialValue: Player(workout))
    }

    var body: some View {
        VStack(spacing: 0) {
            top
            if player.isOver { finished } else { stage }
        }
        .padding(isWide ? 24 : 16)
        .background(Theme.background)
        .task(id: player.end) { await ring() }
        .sensoryFeedback(.success, trigger: rang)
        .confirmationDialog("End this session?", isPresented: $asksToLeave, titleVisibility: .visible) {
            Button("End session", role: .destructive) { dismiss() }.accessibilityIdentifier("confirm-end")
        }
        .sheet(isPresented: $isShowingHelp) { help }
        #if os(iOS)
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .statusBarHidden()
        #endif
        .accessibilityRegion("player")
    }

    // MARK: Around it

    private var top: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                round("End session", "xmark", identifier: "end-session") { if player.isOver { dismiss() } else { asksToLeave = true } }
                VStack(spacing: 1) {
                    Text(workout.title).font(.headline).lineLimit(1)
                    Text("\(player.progress.done) of \(player.progress.total)").font(.subheadline).monospacedDigit().foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity)
                round("How to do it", "info", identifier: "session-help") { isShowingHelp = true }
                    .opacity(shownExercise == nil && shownDrill == nil ? 0 : 1).disabled(shownExercise == nil && shownDrill == nil)
            }
            GeometryReader { space in
                Capsule().fill(Theme.groove).overlay(alignment: .leading) {
                    Capsule().fill(Theme.brand)
                        .frame(width: space.size.width * Double(player.progress.done) / Double(max(1, player.progress.total)))
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .padding(.bottom, 14)
    }

    private func round(_ title: LocalizedStringResource, _ symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { Image(systemName: symbol).font(.body.weight(.semibold)) }
                .labelStyle(.iconOnly).frame(width: 44, height: 44).background(Theme.raised, in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Now

    private var isResting: Bool { if case .rest = player.current { true } else { false } }
    /// While resting, the figure already shows what comes next.
    private var shown: Player.Item? { isResting ? player.next : player.current }
    private var shownExercise: Exercise? { if case .set(let planned, _) = shown { ExerciseLibrary[planned.exercise] } else { nil } }
    private var shownDrill: Drill? { if case .step(let step, _, _) = shown { step.drill.flatMap { DrillLibrary[$0] } } else { nil } }

    private var stage: some View {
        VStack(spacing: 14) {
            figure
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(.rect(cornerRadius: Theme.corner))
                .cardSurface()
                .overlay(alignment: .topLeading) {
                    if isResting { Text("Next").font(.subheadline.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 6).background(Theme.raised, in: .capsule).padding(12) }
                }
            VStack(spacing: 4) {
                Text(name).font(.title2.weight(.bold)).tracking(-0.4).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("session-name")
                Text(detail).foregroundStyle(Theme.secondary).multilineTextAlignment(.center).lineLimit(2)
            }
            if isResting { rest } else { work }
            buttons
        }
    }

    @ViewBuilder private var figure: some View {
        if let shownExercise {
            ExerciseFigure(exercise: shownExercise)
        } else if case .step(let step, _, _) = shown, let motion = SwimMotions[step.drill ?? "stroke-count"] {
            MotionView(motion: motion)
        }
    }

    private var name: String {
        switch shown {
        case .set(let planned, _): ExerciseLibrary[planned.exercise]?.name ?? "–"
        case .step(let step, _, _): step.drill.flatMap { DrillLibrary[$0]?.name.local } ?? String(localized: step.kind.title)
        default: ""
        }
    }

    private var detail: String {
        switch shown {
        case .set(let planned, let number): return String(localized: "Set \(number) of \(planned.sets)")
        case .step(let step, let round, let rounds):
            let target = step.target.text(workout.sport, athlete: model.workouts.athlete)
            return [rounds > 1 ? String(localized: "\(round) of \(rounds)") : nil, target, step.note.isEmpty ? nil : step.note]
                .compactMap { $0 }.joined(separator: " · ")
        default: return ""
        }
    }

    @ViewBuilder private var work: some View {
        switch player.current {
        case .set(let planned, _):
            HStack(spacing: 12) {
                if case .seconds = planned.amount {
                    clock(size: 60)
                } else {
                    let count = load(planned).repetitions ?? 10
                    Dial(title: "Repetitions", value: "\(count)", identifier: "repetitions") { change(planned) { $0.repetitions = min(100, max(1, count + $1)) }($0) }
                }
                if ExerciseLibrary[planned.exercise]?.gear.hasWeight == true || planned.weight != nil {
                    let weight = load(planned).weight ?? 0
                    let step = ExerciseLibrary[planned.exercise]?.gear.weightStep ?? 1
                    Dial(title: "Weight", value: Format.weight(weight), identifier: "weight") { change(planned) { $0.weight = min(500, max(0, weight + Double($1) * step)) }($0) }
                }
            }
        case .step(let step, _, _):
            if player.duration != nil { clock(size: 72) } else { FigureText(step.length.text(workout.sport), size: 64).minimumScaleFactor(0.5) }
        default: EmptyView()
        }
    }

    private var rest: some View {
        VStack(spacing: 6) {
            Text("Rest").font(.headline).foregroundStyle(Theme.good)
            if player.duration != nil { clock(size: 72) } else { Text("Go on when you are ready.").foregroundStyle(Theme.secondary) }
            if player.duration != nil {
                HStack(spacing: 10) {
                    Button("−15 s") { player.addTime(-15) }
                    Button("+15 s") { player.addTime(15) }.accessibilityIdentifier("more-rest")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
    }

    private func clock(size: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let left = (player.timeLeft(at: timeline.date) ?? 0).rounded(.up)
            Button { player.togglePause(now: .now) } label: {
                HStack(spacing: 12) {
                    Text(Format.clock(left)).font(.figure(size)).monospacedDigit().contentTransition(.numericText(countsDown: true))
                    Image(systemName: player.isPaused ? "play.fill" : "pause.fill").font(.title2).foregroundStyle(Theme.secondary)
                }
                .foregroundStyle(left <= 3 ? Theme.accent : Theme.text)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPaused ? "Go on" : "Pause")
            .accessibilityValue(Text(Format.clock(left)))
            .accessibilityIdentifier("clock")
        }
        .frame(maxWidth: .infinity)
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            round("Previous", "chevron.left", identifier: "session-back") { player.goBack(now: .now) }.disabled(player.index == 0)
                .opacity(player.index == 0 ? 0.35 : 1)
            Button(action: done) {
                Text(isResting ? "Skip rest" : "Done").font(.title3.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 46).foregroundStyle(.white)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("session-done")
        }
        .frame(maxWidth: 520)
    }

    private var finished: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(Theme.good).accessibilityHidden(true)
            Text("Session done").font(.largeTitle.weight(.bold))
            Text(
                workout.sport == .strength
                    ? "Your weights are kept for next time. The session itself comes from your watch." : "The session itself comes from your watch."
            )
            .foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            Spacer()
            Button { dismiss() } label: { Text("Close").font(.title3.weight(.semibold)).frame(maxWidth: 520, minHeight: 46).foregroundStyle(.white) }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("session-close")
        }
        .frame(maxWidth: .infinity)
    }

    private var help: some View {
        NavigationStack {
            Group {
                if let shownExercise { ExerciseView(exercise: shownExercise) } else if let shownDrill { DrillView(drill: shownDrill) }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { isShowingHelp = false } } }
        }
        #if os(macOS)
            .frame(width: 760, height: 620)
        #endif
    }

    // MARK: Doing it

    private func done() {
        if case .set(let planned, _) = player.current {
            let load = load(planned)
            model.workouts.use(planned.exercise, weight: load.weight, repetitions: load.repetitions)
        }
        player.advance(now: .now)
    }

    private func load(_ planned: Workout.PlannedExercise) -> Load {
        if let load = loads[planned.exercise] { return load }
        let used = model.workouts.used(planned.exercise)
        // The plan says how often, the last time says how heavy.
        if case .repetitions(let count) = planned.amount { return Load(weight: used?.weight ?? planned.weight, repetitions: count) }
        return Load(weight: used?.weight ?? planned.weight)
    }

    private func change(_ planned: Workout.PlannedExercise, _ change: @escaping (inout Load, Int) -> Void) -> (Int) -> Void {
        { direction in
            var load = load(planned)
            change(&load, direction)
            loads[planned.exercise] = load
        }
    }

    /// Waits for the clock to run out, says so, and goes on.
    private func ring() async {
        guard let end = player.end else { return }
        try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
        guard !Task.isCancelled else { return }
        if !isResting, case .set(let planned, _) = player.current {
            model.workouts.use(planned.exercise, weight: load(planned).weight, repetitions: nil)
        }
        if player.tick(now: .now) {
            rang += 1
            AudioServicesPlaySystemSound(1057)
        }
    }
}

/// A large number between two large buttons.
private struct Dial: View {
    var title: LocalizedStringResource
    var value: String
    var identifier: String
    var change: (Int) -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(Theme.secondary)
            FigureText(value, size: 40).minimumScaleFactor(0.5).accessibilityIdentifier("\(identifier)-value")
            HStack(spacing: 10) {
                button("Less", "minus", -1)
                button("More", "plus", 1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .cardSurface()
        .accessibilityRegion(identifier)
    }

    private func button(_ name: LocalizedStringResource, _ symbol: String, _ direction: Int) -> some View {
        Button { change(direction) } label: {
            Label { Text(name) } icon: { Image(systemName: symbol).font(.title3.weight(.semibold)) }
                .labelStyle(.iconOnly).frame(width: 54, height: 46).background(Theme.raised, in: .rect(cornerRadius: 12)).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityIdentifier("\(identifier)-\(direction > 0 ? "more" : "less")")
    }
}
