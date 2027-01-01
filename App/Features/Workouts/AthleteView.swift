import KulvarModel
import KulvarWorkouts
import SwiftUI

/// The thresholds that turn shares into watts and paces.
struct AthleteView: View {
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.dismiss) private var dismiss
    @State private var suggestion: Double?

    var body: some View {
        @Bindable var workouts = personal.workouts
        NavigationStack {
            Form {
                Section {
                    Stepper(
                        value: Binding {
                            workouts.athlete.ftp ?? 200
                        } set: {
                            workouts.athlete.ftp = $0
                        }, in: 60...600, step: 5
                    ) {
                        row("FTP", workouts.athlete.ftp.map { "\(Format.whole($0)) W" } ?? "–")
                    }
                    .accessibilityIdentifier("ftp")
                    if let suggestion, suggestion != workouts.athlete.ftp {
                        Button("Use \(Format.whole(suggestion)) W") { workouts.athlete.ftp = suggestion }.accessibilityIdentifier("use-ftp")
                    }
                } header: {
                    Text("Bike")
                } footer: {
                    Text(
                        suggestion == nil
                            ? "The power you can hold for about an hour. Kulvar suggests it once you have rides with power."
                            : "The power you can hold for about an hour. The suggestion is 95% of your best 20 minutes in the last 90 days.")
                }
                Section {
                    pace("Run", .run, $workouts.athlete.runThreshold, metres: 1000, step: 5)
                    pace("Swim", .swim, $workouts.athlete.swimThreshold, metres: 100, step: 1)
                } header: {
                    Text("Threshold pace")
                } footer: {
                    Text("The pace you can hold for about an hour. It shows how hard a step is and how long a workout takes.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Your numbers")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("athlete-done") } }
        }
        .task { suggestion = await training.suggestedFTP() }
        #if os(macOS)
            .frame(width: 480, height: 440)
        #endif
        .accessibilityIdentifier("screen-athlete")
    }

    private func row(_ title: LocalizedStringResource, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
    }

    /// Up means faster, so fewer seconds.
    private func pace(_ title: LocalizedStringResource, _ sport: Sport, _ speed: Binding<Double>, metres: Double, step: Double) -> some View {
        func change(_ seconds: Double) { speed.wrappedValue = metres / min(900, max(40, (metres / speed.wrappedValue).rounded() + seconds)) }
        return Stepper {
            row(title, Format.effort(speed.wrappedValue, sport: sport) ?? "–")
        } onIncrement: {
            change(-step)
        } onDecrement: {
            change(step)
        }
    }
}
