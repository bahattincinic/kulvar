import KulvarHealth
import SwiftUI

/// Recovery and weight, for those who want them. Nothing is read, and nothing asked for, before that.
struct BodySection: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(PersonalDataStore.self) private var personal
    @Environment(BodyCoordinator.self) private var measures

    var body: some View {
        if sessions.phase == .ready {
            Section("Recovery and weight") {
                Toggle(isOn: Binding { personal.body.showsRecovery } set: { measures.setRecovery($0) }) { Text(.recovery) }
                    .accessibilityIdentifier("shows-recovery")
                Text(recoveryNote).settingsNote()
                Toggle(isOn: Binding { personal.body.showsWeight } set: { measures.setWeight($0) }) { Text(.bodyWeight) }
                    .accessibilityIdentifier("shows-weight")
                #if os(iOS)
                    if personal.body.showsWeight, HealthScale.isAvailable, !sessions.isDemo {
                        Toggle(
                            "Read and add weight in Apple Health",
                            isOn: Binding { personal.body.usesAppleHealth } set: { isOn in Task { await measures.setWeightInAppleHealth(isOn) } })
                        if personal.body.usesAppleHealth, !HealthScale().canWrite {
                            Text("Kulvar may not add weights. To change that, open the Health app, tap your picture, then Apps, Kulvar.")
                                .settingsNote()
                        }
                    }
                #endif
                Text("Shows your weight and a goal for it in the plan, and offers a card for the overview. What you enter stays on this device; turning this off only hides it.")
                    .settingsNote()
                switch personal.body.problem {
                case .needsPermission:
                    Text("Polar has not allowed this yet. Kulvar asked only for your training when you connected it.")
                    PolarPermissionButton()
                case .failed(let failure): Text(failure.message(for: sessions.source)).settingsNote()
                case nil: EmptyView()
                }
            }
        }
    }

    private var recoveryNote: LocalizedStringResource {
        switch sessions.source {
        case .garmin: "Reads sleep, heart rate variability, resting heart rate and steps from Garmin, and shows them on the overview and in the analysis. Turning it off deletes them from this device."
        case .polar: "Reads sleep, heart rate variability and steps from Polar, and shows them on the overview and in the analysis. Turning it off deletes them from this device."
        case .health: "Reads sleep, heart rate variability, resting heart rate and steps from Apple Health, and shows them on the overview and in the analysis. Turning it off deletes them from Kulvar."
        }
    }
}
