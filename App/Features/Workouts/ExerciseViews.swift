import KulvarWorkouts
import SwiftUI

/// The figure doing an exercise, or a sign that there is only text.
struct ExerciseFigure: View {
    var exercise: Exercise?
    var isPlaying = true
    var speed = 1.0

    var body: some View {
        if let exercise, let movement = exercise.movement {
            MotionView(motion: movement.motion, working: Set(exercise.muscles.prefix(2)), isPlaying: isPlaying, speed: speed)
        } else {
            Image(systemName: "figure.flexibility").font(.title2).foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityHidden(true)
        }
    }
}

/// All exercises, by muscle and equipment. With `pick` it chooses one for a workout.
struct ExerciseLibraryView: View {
    var pick: ((Exercise) -> Void)?
    @Environment(\.isWideLayout) private var isWide
    @State private var search = ""
    @State private var muscle: Muscle?
    @State private var gear: Equipment?

    var body: some View {
        let all = ExerciseLibrary.search(search, muscle: muscle, gear: gear)
        // Those that can be seen moving come first.
        let found = all.filter { $0.movement != nil } + all.filter { $0.movement == nil }
        Page(title: "Exercises") {
            SearchField(text: $search, prompt: "Name, muscle or equipment").frame(maxWidth: isWide ? 360 : .infinity)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    MenuPill(label: "Equipment", selection: $gear, options: [nil] + Equipment.allCases, identifier: "gear") {
                        $0.map { String(localized: $0.title) } ?? String(localized: "All equipment")
                    }
                    ForEach([nil] + Muscle.allCases, id: \.self) { option in
                        FilterChip(title: option?.title ?? "All muscles", isSelected: muscle == option) { muscle = option }
                            .accessibilityIdentifier("muscle-\(option?.rawValue ?? "all")")
                    }
                }
            }
            .scrollClipDisabled()
            Text("\(found.count) exercises").font(.subheadline).foregroundStyle(Theme.secondary)
            if found.isEmpty { ContentUnavailableView.search(text: search) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: isWide ? 210 : 158), spacing: 12)], spacing: 12) {
                ForEach(found) { exercise in
                    NavigationLink(value: exercise) {
                        VStack(alignment: .leading, spacing: 6) {
                            ExerciseFigure(exercise: exercise, isPlaying: false).frame(height: 116)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name).font(.subheadline.weight(.semibold)).lineLimit(2, reservesSpace: true)
                                Text(exercise.kindOfExercise).font(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
                            }
                            .padding([.horizontal, .bottom], 12)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .clipShape(.rect(cornerRadius: Theme.corner))
                        .cardSurface()
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("exercise")
                    .overlay(alignment: .topTrailing) { if let pick { PickButton(name: exercise.name) { pick(exercise) } } }
                }
            }
        }
        .modifier(InlineTitle())
        .accessibilityIdentifier("screen-exercises")
    }
}

extension Exercise {
    var kindOfExercise: String {
        [muscles.first.map { String(localized: $0.title) }, String(localized: gear.title)].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Adds something from a library without opening it first.
struct PickButton: View {
    var name: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Add \(name)", systemImage: "plus").labelStyle(.iconOnly).font(.body.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(Theme.accent, in: .circle).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(3)
        .accessibilityIdentifier("pick")
    }
}

struct FilterChip: View {
    var title: LocalizedStringResource
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 7)
                .foregroundStyle(isSelected ? Theme.background : Theme.text)
                .background(isSelected ? Theme.text : Theme.card, in: .capsule)
                .overlay { if !isSelected { Capsule().strokeBorder(Theme.line) } }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One exercise: the movement, the muscles, and how to do it.
struct ExerciseView: View {
    var exercise: Exercise
    var pick: ((Exercise) -> Void)?

    var body: some View {
        MoveSheet(
            title: exercise.name, tags: [exercise.gear.title] + exercise.muscles.map(\.title),
            motion: exercise.movement?.motion, working: Set(exercise.muscles.prefix(2))
        ) {
            if exercise.movement != nil {
                Text("The figure shows the basic movement. Grip and stance are in the text.").font(.footnote).foregroundStyle(Theme.secondary)
            }
            Card("How to do it", symbol: "list.number") { NumberedSteps(steps: exercise.steps.local) }
        }
        .toolbar {
            if let pick {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { pick(exercise) }.accessibilityIdentifier("pick-exercise")
                }
            }
        }
        .accessibilityIdentifier("screen-exercise")
    }
}

struct NumberedSteps: View {
    var steps: [String]

    var body: some View {
        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(index + 1)").font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent).monospacedDigit().frame(minWidth: 16)
                Text(step).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The page of an exercise or a drill: a large figure that can be slowed down, and the text below or beside it.
struct MoveSheet<Content: View>: View {
    var title: String
    var tags: [LocalizedStringResource]
    var motion: Motion?
    var working: Set<Muscle> = []
    @ViewBuilder var content: Content
    @Environment(\.isWideLayout) private var isWide
    @State private var isPlaying = true
    @State private var isSlow = false

    var body: some View {
        ScrollView {
            Group {
                if isWide {
                    HStack(alignment: .top, spacing: Theme.spacing) {
                        VStack(alignment: .leading, spacing: Theme.spacing) { heading; figure }.frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: Theme.spacing) { content }.frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(alignment: .leading, spacing: Theme.spacing) { heading; figure; content }
                }
            }
            .padding(.horizontal, isWide ? 28 : Theme.spacing)
            .padding(.vertical, isWide ? 22 : 8)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        .navigationTitle(Text(verbatim: title))
        .modifier(InlineTitle())
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title2.weight(.bold)).tracking(-0.5).accessibilityAddTraits(.isHeader)
            WrappingRow {
                ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in
                    Text(tag).font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.raised, in: .capsule)
                }
            }
        }
    }

    @ViewBuilder private var figure: some View {
        if let motion {
            MotionView(motion: motion, working: working, isPlaying: isPlaying, speed: isSlow ? 0.35 : 1)
                .frame(height: isWide ? 420 : 290)
                .clipShape(.rect(cornerRadius: Theme.corner))
                .cardSurface()
                .overlay(alignment: .bottomTrailing) {
                    HStack(spacing: 8) {
                        Button { isSlow.toggle() } label: {
                            Label("Slow motion", systemImage: "tortoise.fill").labelStyle(.iconOnly)
                                .foregroundStyle(isSlow ? Theme.accent : Theme.text).frame(width: 44, height: 44).floatingCircle()
                        }
                        .accessibilityAddTraits(isSlow ? .isSelected : [])
                        .accessibilityIdentifier("slow-motion")
                        Button { isPlaying.toggle() } label: {
                            Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill").labelStyle(.iconOnly)
                                .frame(width: 44, height: 44).floatingCircle()
                        }
                        .accessibilityIdentifier("play-figure")
                    }
                    .buttonStyle(.plain)
                    .padding(12)
                }
        }
    }
}
