import AuthenticationServices
import Charts
import KulvarModel
import KulvarPolar
import KulvarStats
import SwiftUI

/// Sleep, heart rate variability, resting heart rate and steps next to the training, against the person's own usual.
struct RecoveryView: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(BodyCoordinator.self) private var coordinator
    @Environment(\.isWideLayout) private var isWide
    @State private var range = Range.month
    @State private var load: [Fitness.Day] = []

    enum Range: Int, CaseIterable, Identifiable {
        case month = 30, threeMonths = 91, year = 364
        var id: Int { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .month: "30 days"
            case .threeMonths: "3 months"
            case .year: "1 year"
            }
        }
    }

    var body: some View {
        let now = Calendar.trainingNow()
        let recovery = Recovery(personal.body.days, now: now)
        let measures = recovery.measures
        Page(title: .recovery) {
            BodyProblem()
            if measures.isEmpty {
                NoRecovery(isReading: personal.body.isReading)
            } else {
                if let finding = recovery.finding(load: load) {
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(finding.title).font(.title3.weight(.semibold))
                            Text(finding.sentence).font(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .accessibilityRegion("recovery-finding")
                }
                ControlRow {
                    Segments(selection: $range, options: Range.allCases, identifier: "recovery-range") { $0.title }
                }
                LazyVGrid(columns: Array(repeating: GridItem(spacing: Theme.spacing, alignment: .top), count: isWide ? 2 : 1), spacing: Theme.spacing) {
                    ForEach(measures) { MeasureCard(measure: $0, recovery: recovery, count: range.rawValue) }
                    if !load.isEmpty { LoadCard(load: load, count: range.rawValue) }
                }
                explanation(measures)
            }
        }
        .task(id: training.activities) {
            let activities = training.activities
            let load = await inBackground { Fitness.days(activities, load: TrainingLoad(activities), now: Calendar.trainingNow()) }
            // Not by whether the task was cancelled: changing tabs can do that to a page that stays.
            if activities == training.activities { self.load = load }
        }
        .accessibilityIdentifier("screen-recovery")
    }

    private func explanation(_ measures: [RecoveryMeasure]) -> some View {
        Card("How to read this") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your usual is the average of the four weeks before a day. Kulvar makes no score of it: how you feel counts as much as these numbers.")
                if !measures.contains(.sleep) {
                    Text("There is no sleep in the last four weeks. A watch only measures it when it is worn at night.")
                        .accessibilityIdentifier("no-sleep")
                }
                if sessions.source == .polar, !coordinator.measuresFromHealth.contains(.restingHeartRate) { Text("Polar does not say what your resting heart rate was on a day.") }
                Text("This is no medical advice.")
            }
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
        }
    }
}

struct NoRecovery: View {
    var isReading: Bool

    var body: some View {
        if isReading {
            VStack(spacing: 14) {
                ProgressView()
                Text("Reading your days").foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 320)
        } else {
            ContentUnavailableView {
                Label("Nothing measured in the last four weeks", systemImage: "moon.zzz")
            } description: {
                Text("Sleep, heart rate variability, resting heart rate and steps appear here once your watch has measured them.")
            }
            .frame(maxWidth: .infinity, minHeight: 320)
        }
    }
}
