import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

/// How much of the last four weeks was easy, moderate and hard, next to the four before.
struct IntensityCard: View {
    var activities: [Activity]
    var now: Date

    var body: some View {
        let span = Intensity.fourWeeks(until: now)
        let intensity = Intensity(activities, in: span)
        let before = Intensity(activities, in: DateInterval(start: span.start.addingTimeInterval(-span.duration), end: span.start))
        Card("Easy and hard") {
            if let share = intensity.easyShare {
                Headline(figure: Format.share(share), sentence: sentence(before), size: 32)
                bar(intensity)
                VStack(spacing: 8) {
                    line("Easy", "Zones 1 and 2", intensity.easy, of: intensity.total, 0)
                    line("Moderate", "Zone 3", intensity.moderate, of: intensity.total, 1)
                    line("Hard", "Zones 4 and 5", intensity.hard, of: intensity.total, 2)
                }
                if intensity.measured < intensity.sessions {
                    Text("From \(intensity.measured) of \(intensity.sessions) sessions. The others have no heart rate.")
                        .font(.caption).foregroundStyle(Theme.secondary)
                }
            } else {
                Text("No run, ride or swim of the last four weeks has a heart rate.").foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityRegion("intensity-card")
    }

    private func sentence(_ before: Intensity) -> String {
        guard let share = before.easyShare else { return String(localized: "Easy running, cycling and swimming in the last four weeks") }
        return String(localized: "Easy running, cycling and swimming in the last four weeks. In the four before it was \(Format.share(share)).")
    }

    /// One hue, stronger with the effort.
    private static let opacities = [0.35, 0.65, 1.0]

    private func bar(_ intensity: Intensity) -> some View {
        let parts = [intensity.easy, intensity.moderate, intensity.hard]
        return GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(parts.indices, id: \.self) { index in
                    if parts[index] > 0 {
                        Theme.heart.opacity(Self.opacities[index]).frame(width: max(parts[index] / intensity.total * (geometry.size.width - 4), 2))
                    }
                }
            }
        }
        .frame(height: 14)
        .clipShape(.capsule)
        .accessibilityHidden(true)
    }

    private func line(_ title: LocalizedStringResource, _ zones: LocalizedStringResource, _ seconds: Double, of total: Double, _ index: Int) -> some View {
        HStack(spacing: 10) {
            Circle().fill(Theme.heart.opacity(Self.opacities[index])).frame(width: 9, height: 9)
            Text(title)
            Text(zones).font(.caption).foregroundStyle(Theme.secondary)
            Spacer(minLength: 8)
            Text(Format.hours(seconds)).foregroundStyle(Theme.secondary)
            Text(Format.share(seconds / total)).fontWeight(.semibold).frame(minWidth: 44, alignment: .trailing)
        }
        .font(.subheadline)
        .lineLimit(1)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

/// How many weeks in a row there was training, and on how many days of each.
struct RhythmCard: View {
    var activities: [Activity]
    var now: Date

    var body: some View {
        let rhythm = TrainingRhythm(activities, now: now)
        Card("Consistency") {
            Headline(figure: String(localized: "\(rhythm.streak) weeks"), sentence: sentence(rhythm), size: 32)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(rhythm.weeks) { week in column(week, isRunning: week.id == rhythm.weeks.last?.id) }
            }
            HStack {
                Text("11 weeks ago")
                Spacer()
                Text("This week")
            }
            .font(.caption)
            .foregroundStyle(Theme.secondary)
            .accessibilityHidden(true)
            HStack(alignment: .top) {
                if let average = rhythm.average {
                    StatTile(title: "Days a week", value: average.formatted(.number.precision(.fractionLength(1))))
                }
                StatTile(title: "Longest streak", value: String(localized: "\(rhythm.longest) weeks"))
            }
        }
        .accessibilityRegion("rhythm-card")
    }

    private func sentence(_ rhythm: TrainingRhythm) -> String {
        if rhythm.streak == 0 { return String(localized: "The next session starts a new streak.") }
        if rhythm.weeks.last?.days == 0 { return String(localized: "in a row with training. This week still needs its first session.") }
        return String(localized: "in a row with training. Days of rest do not break it.")
    }

    /// Seven places, one for each day of the week, filled from below.
    private func column(_ week: TrainingRhythm.Week, isRunning: Bool) -> some View {
        VStack(spacing: 3) {
            ForEach((0..<7).reversed(), id: \.self) { place in
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(place < week.days ? AnyShapeStyle(Theme.brand.opacity(isRunning ? 1 : 0.7)) : AnyShapeStyle(Theme.groove))
                    .frame(height: 9)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(Period(.week, containing: week.start).compactTitle(now: now))
        .accessibilityValue(Text("\(week.days) training days"))
    }
}

/// The sessions Kulvar can lead through, one tap from the first screen.
struct PlayCard: View {
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: Workout?
    @State private var played: Workout?

    var body: some View {
        let shown = Array(personal.workouts.all.filter(\.canPlay).prefix(3))
        Card("Quick start") {
            if shown.isEmpty {
                Text("Put a session together, then play it at the gym or at the pool.").foregroundStyle(Theme.secondary)
                NewWorkoutMenu { edited = $0 }
            } else {
                VStack(spacing: 6) { ForEach(shown) { workout in WorkoutLine(workout: workout) { played = workout } } }
            }
        }
        .modifier(EditorCover(workout: $edited))
        .modifier(PlayerCover(workout: $played))
        .accessibilityRegion("play-card")
    }
}

/// Weight with its goal, as in the plan.
struct WeightCard: View {
    var now: Date

    var body: some View {
        Card { WeightLane(now: now) }.accessibilityRegion("overview-weight")
    }
}
