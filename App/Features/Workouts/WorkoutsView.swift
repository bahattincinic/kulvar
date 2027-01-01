import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

/// Leads to a workout's page. The workout itself changes while its page is open.
struct WorkoutLink: Hashable {
    var id: Workout.ID
}

/// Everything someone can take along to a session: their workouts, and the libraries these are made from.
struct WorkoutsView: View {
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide
    @State private var sport: Sport?
    @State private var search = ""
    @State private var edited: Workout?
    @State private var played: Workout?

    var body: some View {
        let all = personal.workouts.all
        let shown = all.filter { workout in
            (sport == nil || workout.sport == sport)
                && (search.isEmpty || workout.title.localizedStandardContains(search) || workout.note.localizedStandardContains(search))
        }
        Page(title: "Workouts") {
            HStack(spacing: Theme.spacing) {
                LibraryTile(
                    title: "Exercises", count: ExerciseLibrary.all.count, page: .exercises, motion: StrengthPattern.squat.motion(with: .bar),
                    working: [.quads, .glutes])
                LibraryTile(title: "Swimming drills", count: DrillLibrary.all.count, page: .drills, motion: SwimMotions["catch-up"])
            }
            if all.isEmpty {
                ContentUnavailableView {
                    Label("No workouts yet", systemImage: "figure.strengthtraining.traditional")
                } description: {
                    Text("Put a session together, then play it at the gym or at the pool.")
                }
                .frame(minHeight: 260)
            } else {
                if all.count > 3 {
                    SearchField(text: $search, prompt: "Name").frame(maxWidth: isWide ? 320 : .infinity)
                }
                SportFilter(selection: $sport, sports: Workout.sports.filter { sport in all.contains { $0.sport == sport } })
                if shown.isEmpty {
                    ContentUnavailableView.search(text: search)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(spacing: Theme.spacing), count: isWide ? 2 : 1), spacing: Theme.spacing) {
                        ForEach(shown) { workout in
                            WorkoutRow(workout: workout) { played = workout }
                        }
                    }
                }
            }
        } controls: {
            NewWorkoutMenu { edited = $0 }
        }
        .modifier(EditorCover(workout: $edited))
        .modifier(PlayerCover(workout: $played))
        .modifier(InlineTitle())
        .accessibilityIdentifier("screen-workouts")
    }
}

struct NewWorkoutMenu: View {
    var create: (Workout) -> Void
    @Environment(AppRouter.self) private var router
    @State private var isImporting = false

    var body: some View {
        Menu {
            ForEach(Workout.sports) { sport in
                Button {
                    create(.starting(sport))
                } label: {
                    Label {
                        Text(sport.title)
                    } icon: {
                        Image(systemName: sport.symbol)
                    }
                }
                .accessibilityIdentifier("new-\(sport.rawValue)")
            }
            Divider()
            Button("Route", systemImage: "map") { create(Workout(title: "", sport: .run, route: Route(points: []))) }.accessibilityIdentifier("new-route")
            Button("From a file…", systemImage: "square.and.arrow.down") { isImporting = true }.accessibilityIdentifier("import-workout")
        } label: {
            Label("Add workout", systemImage: "plus")
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .fixedSize()
        .accessibilityIdentifier("add-workout")
        // Files from a chat often arrive without a known type. What is inside decides.
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.kulvarWorkout, .gpx, .fit, .zwo, .xml, .data]) { result in
            if case .success(let url) = result { router.file = url }
        }
    }
}

extension Workout {
    /// Something to change rather than an empty page.
    static func starting(_ sport: Sport) -> Workout {
        switch sport {
        case .swim:
            Workout(
                title: "", sport: sport,
                blocks: [
                    Block(steps: [Step(.warmUp, .distance(200))]),
                    Block(repeats: 4, steps: [Step(.work, .distance(50)), Step(.rest, .time(15))]),
                    Block(steps: [Step(.coolDown, .distance(100))]),
                ], poolLength: 25)
        case .ride:
            Workout(
                title: "", sport: sport,
                blocks: [
                    Block(steps: [Step(.warmUp, .time(600), .power(0.5, 0.75))]),
                    Block(repeats: 4, steps: [Step(.work, .time(300), .power(0.95, 1.05)), Step(.recovery, .time(180), .power(0.5, 0.55))]),
                    Block(steps: [Step(.coolDown, .time(600), .power(0.4, 0.55))]),
                ])
        case .run:
            Workout(
                title: "", sport: sport,
                blocks: [
                    Block(steps: [Step(.warmUp, .time(600))]),
                    Block(repeats: 5, steps: [Step(.work, .distance(1000)), Step(.recovery, .time(120))]),
                    Block(steps: [Step(.coolDown, .time(600))]),
                ])
        default: Workout(title: "", sport: sport)
        }
    }
}

private struct LibraryTile: View {
    var title: LocalizedStringResource
    var count: Int
    var page: PlanPage
    var motion: Motion?
    var working: Set<Muscle> = []

    var body: some View {
        NavigationLink(value: page) {
            VStack(alignment: .leading, spacing: 0) {
                if let motion { MotionView(motion: motion, working: working, speed: 0.7).frame(height: 128) }
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                        Text(count.formatted()).font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary)
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity)
            .clipShape(.rect(cornerRadius: Theme.corner))
            .cardSurface()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library-\(page)")
    }
}

private struct WorkoutRow: View {
    var workout: Workout
    var play: () -> Void
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        NavigationLink(value: WorkoutLink(id: workout.id)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    IconCircle(symbol: workout.symbol, color: Theme.color(workout.sport))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(workout.title).font(.headline).lineLimit(1)
                        Text(workout.summary(for: personal.workouts.athlete)).font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                    Spacer(minLength: workout.canPlay ? 48 : 0)
                }
                if let route = workout.route {
                    RouteThumbnail(route: route)
                } else if !workout.blocks.isEmpty {
                    WorkoutChart(workout: workout, athlete: personal.workouts.athlete).frame(height: 44)
                } else if workout.sport == .strength {
                    ExerciseStrip(exercises: workout.exercises)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardSurface()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout")
        .overlay(alignment: .topTrailing) {
            if workout.canPlay {
                Button(action: play) {
                    Label("Play", systemImage: "play.fill").labelStyle(.iconOnly).foregroundStyle(.white)
                        .frame(width: 44, height: 44).background(Theme.accent, in: .circle)
                }
                .buttonStyle(.plain)
                .padding(12)
                .accessibilityIdentifier("play-row")
            }
        }
    }
}

/// The first few figures of a strength session.
private struct ExerciseStrip: View {
    var exercises: [Workout.PlannedExercise]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(exercises.prefix(5)) { planned in
                ExerciseFigure(exercise: ExerciseLibrary[planned.exercise], isPlaying: false)
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(Theme.raised.opacity(0.6), in: .rect(cornerRadius: 9))
            }
        }
        .accessibilityHidden(true)
    }
}

/// How hard each step is, from left to right. As in TrainingPeaks, taller is harder.
struct WorkoutChart: View {
    var workout: Workout
    var athlete: Athlete

    var body: some View {
        let steps = workout.allSteps
        let lengths = steps.map { max(workout.extent(of: $0, athlete: athlete)?.duration ?? 120, 1) }
        let total = lengths.reduce(0, +)
        Canvas { context, size in
            var x = 0.0
            let scale = size.height / 1.25
            for (step, length) in zip(steps, lengths) {
                let width = length / total * size.width
                let range = workout.intensity(of: step, athlete: athlete)
                let (low, high) = (min(range.lowerBound, 1.25) * scale, min(range.upperBound, 1.25) * scale)
                // Only a warm-up and a cool-down change on the way. Elsewhere a range is a range.
                let (from, to) = step.kind == .warmUp ? (low, high) : step.kind == .coolDown ? (high, low) : (high, high)
                let gap = width > 3 ? 1.0 : 0.3
                var path = Path()
                path.addLines([
                    CGPoint(x: x, y: size.height), CGPoint(x: x, y: size.height - from),
                    CGPoint(x: x + width - gap, y: size.height - to), CGPoint(x: x + width - gap, y: size.height),
                ])
                context.fill(path, with: .color(step.kind.color.opacity(step.kind == .rest ? 0.45 : 1)))
                x += width
            }
        }
        .accessibilityHidden(true)
    }
}
