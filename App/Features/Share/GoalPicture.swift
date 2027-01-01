#if os(iOS)
    import KulvarModel
    import KulvarStats
    import SwiftUI

    /// Goals as lanes. One alone gets the whole picture.
    struct GoalPicture: View {
        var goals: [Goal]
        var activities: [Activity]
        var now: Date
        /// Whether to say how each goal stands against an even pace.
        var showsPace: Bool
        var look: PictureLook
        var format: PictureFormat
        var photo: UIImage?

        var body: some View {
            PictureFrame(look: look, format: format, photo: photo) { u in
                if goals.count == 1 { single(goals[0], u) } else { list(u) }
            }
        }

        private func single(_ goal: Goal, _ u: CGFloat) -> some View {
            let progress = GoalProgress(goal, activities: activities, now: now)
            return VStack(alignment: .leading, spacing: 16 * u) {
                VStack(alignment: .leading, spacing: 2 * u) {
                    name(goal, progress).font(.system(size: 19 * u, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    FigureText(goal.metric.format(progress.done), size: 66 * u).minimumScaleFactor(0.5)
                    HStack {
                        Text("of \(goal.metric.format(goal.target))").foregroundStyle(look.faint)
                        Spacer()
                        Text(Format.portion(progress.share)).fontWeight(.bold).monospacedDigit()
                    }
                    .font(.system(size: 18 * u))
                }
                bar(goal, progress, 12 * u)
                if showsPace { Text(goal.sentence(progress)).font(.system(size: 15 * u, weight: .medium)) }
            }
        }

        private func list(_ u: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 22 * u) {
                VStack(alignment: .leading, spacing: 1 * u) {
                    Text("Goals").font(.system(size: 34 * u, weight: .bold)).tracking(-0.8)
                    Text(Format.day(now)).font(.system(size: 14 * u)).foregroundStyle(look.faint)
                }
                ForEach(goals) { goal in
                    let progress = GoalProgress(goal, activities: activities, now: now)
                    VStack(alignment: .leading, spacing: 5 * u) {
                        HStack {
                            name(goal, progress).font(.system(size: 13 * u, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength: 6)
                            Text(Format.portion(progress.share)).font(.system(size: 15 * u, weight: .bold)).monospacedDigit()
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 6 * u) {
                            FigureText(goal.metric.format(progress.done), size: 27 * u)
                            Text("of \(goal.metric.format(goal.target))").font(.system(size: 13 * u)).foregroundStyle(look.faint)
                        }
                        .lineLimit(1)
                        bar(goal, progress, 7 * u)
                        if showsPace { Text(goal.sentence(progress)).font(.system(size: 12 * u)).foregroundStyle(look.faint) }
                    }
                }
            }
        }

        private func name(_ goal: Goal, _ progress: GoalProgress) -> some View {
            HStack(spacing: 7) {
                Image(systemName: goal.sport?.symbol ?? "target").foregroundStyle(look.color(goal.color))
                Text(goal.title(in: progress.period))
            }
        }

        private func bar(_ goal: Goal, _ progress: GoalProgress, _ height: CGFloat) -> some View {
            GeometryReader { space in
                let width = space.size.width
                Capsule().fill(look.ink.opacity(0.18))
                Capsule().fill(look.color(goal.color)).frame(width: max(min(progress.share, 1) * width, height))
                if showsPace, !progress.isReached {
                    Capsule().fill(look.ink).frame(width: height * 0.4, height: height * 2)
                        .offset(x: min(progress.expected / max(goal.target, 1), 1) * width - height * 0.2, y: -height / 2)
                }
            }
            .frame(height: height)
            .padding(.vertical, height / 2)
        }
    }

    /// Makes a picture of the goals that are chosen for it.
    struct GoalPictureSheet: View {
        /// More would be too small to read.
        private static let most = 5

        @Environment(TrainingStore.self) private var training
        @Environment(PersonalDataStore.self) private var personal
        @AppStorage("goalPace") private var showsPace = true
        @AppStorage("recapLook") private var look = PictureLook.night
        @AppStorage("recapFormat") private var format = PictureFormat.story
        /// Nil until something is chosen, which stands for the first ones.
        @State private var chosen: Set<Goal.ID>?
        @State private var photo: UIImage?

        var body: some View {
            let all = Granularity.allCases.flatMap { granularity in personal.goals.all.filter { $0.granularity == granularity } }
            let shown = chosen.map { chosen in all.filter { chosen.contains($0.id) } } ?? Array(all.prefix(Self.most))
            PictureEditor(title: "Share picture", name: String(localized: "Goals"), format: format) {
                GoalPicture(
                    goals: shown, activities: training.activities, now: Calendar.trainingNow(), showsPace: showsPace,
                    look: photo == nil ? look : .photo, format: format, photo: photo)
            } controls: {
                if all.count > 1 {
                    ChipRow {
                        ForEach(all) { goal in
                            let isOn = shown.contains(goal)
                            PictureChip(
                                title: "\(goal.sportTitle) · \(goal.metric.format(goal.target))", isOn: isOn, identifier: "picture-goal"
                            ) { chosen = Set(shown.map(\.id)).symmetricDifference([goal.id]) }
                            // One has to stay.
                            .disabled(isOn ? shown.count == 1 : shown.count == Self.most)
                        }
                    }
                }
                PictureChip(title: String(localized: "Even pace"), isOn: showsPace, identifier: "picture-pace") { showsPace.toggle() }
                LookChoice(format: $format, look: $look, photo: $photo)
            }
        }
    }
#endif
