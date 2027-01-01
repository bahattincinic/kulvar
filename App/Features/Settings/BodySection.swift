import KulvarHealth
import KulvarModel
import SwiftUI

/// Recovery and weight, for those who want them. Nothing is read, and nothing asked for, before that.
struct BodySection: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(PersonalDataStore.self) private var personal
    @Environment(BodyCoordinator.self) private var measures

    var body: some View {
        if sessions.phase == .ready {
            Section("Recovery and weight") {
                Toggle(
                    isOn: Binding {
                        personal.body.showsRecovery
                    } set: {
                        measures.setRecovery($0)
                    }
                ) { Text(.recovery) }
                .accessibilityIdentifier("shows-recovery")
                Text(recoveryNote).settingsNote()
                // Next to the switch, where someone who just used it looks.
                ForEach(personal.body.problems, id: \.self) { problem in
                    switch problem {
                    case .needsPermission:
                        Text("Polar has not allowed this yet. Kulvar asked only for your training when you connected it.")
                        PolarPermissionButton()
                    case .failed(let failure, let place): Text(failure.message(for: place)).settingsNote()
                    }
                }
                if personal.body.showsRecovery, measures.canChooseHealth { places }
                Toggle(
                    isOn: Binding {
                        personal.body.showsWeight
                    } set: {
                        measures.setWeight($0)
                    }
                ) { Text(.bodyWeight) }
                .accessibilityIdentifier("shows-weight")
                #if os(iOS)
                    if personal.body.showsWeight, HealthScale.isAvailable, !sessions.isDemo {
                        Toggle(
                            "Read and add weight in Apple Health",
                            isOn: Binding {
                                personal.body.usesAppleHealth
                            } set: { isOn in
                                Task { await measures.setWeightInAppleHealth(isOn) }
                            })
                        if personal.body.usesAppleHealth, !HealthScale().canWrite {
                            Text("Kulvar may not add weights. To change that, open the Health app, tap your picture, then Apps, Kulvar.")
                                .settingsNote()
                        }
                    }
                #endif
                Text("Shows your weight and a goal for it in the plan, and offers a card for the overview. What you enter stays on this device; turning this off only hides it.")
                    .settingsNote()
            }
        }
    }

    /// Where each measure comes from. Your training keeps its one source.
    @ViewBuilder private var places: some View {
        ForEach(RecoveryMeasure.allCases) { measure in
            Picker(
                selection: Binding {
                    measures.measuresFromHealth.contains(measure)
                } set: {
                    measures.take(measure, fromHealth: $0)
                }
            ) {
                Group {
                    if sessions.source.measures.contains(measure) { Text(verbatim: sessions.source.name) } else { Text("Not measured") }
                }
                .tag(false)
                Text(verbatim: Source.health.name).tag(true)
            } label: {
                Text(measure.title)
            }
            .accessibilityIdentifier("place-\(measure.rawValue)")
        }
        Text("Each comes from one place and is never added up. Your training still comes from \(sessions.source.name) alone.").settingsNote()
        if !missing.isEmpty, !personal.body.isReading {
            Text(
                "Apple Health shows Kulvar nothing for: \(missing.map { String(localized: $0.title) }.formatted(.list(type: .and))). If there should be something, open the Health app, tap your picture, then Apps, Kulvar."
            )
            .settingsNote()
            .accessibilityIdentifier("nothing-in-health")
        }
    }

    /// Apple Health does not say whether something was not measured or not allowed.
    private var missing: [RecoveryMeasure] {
        RecoveryMeasure.allCases.filter { measure in
            measures.measuresFromHealth.contains(measure) && !personal.body.days.contains { measure.value($0) != nil }
        }
    }

    private var recoveryNote: LocalizedStringResource {
        if !measures.measuresFromHealth.isEmpty {
            return "Reads what you choose below, and shows it on the overview and in the analysis. Turning it off deletes it from Kulvar."
        }
        return switch sessions.source {
        case .garmin:
            "Reads sleep, heart rate variability, resting heart rate and steps from Garmin, and shows them on the overview and in the analysis. Turning it off deletes them from this device."
        case .polar: "Reads sleep, heart rate variability and steps from Polar, and shows them on the overview and in the analysis. Turning it off deletes them from this device."
        case .health:
            "Reads sleep, heart rate variability, resting heart rate and steps from Apple Health, and shows them on the overview and in the analysis. Turning it off deletes them from Kulvar."
        }
    }
}
