import KulvarHealth
import SwiftUI

/// Recovery and weight, for those who want them. Nothing is read, and nothing asked for, before that.
struct BodySection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.phase == .ready {
            Section("Recovery and weight") {
                Toggle(isOn: Binding { model.body.showsRecovery } set: { model.setRecovery($0) }) { Text(.recovery) }
                    .accessibilityIdentifier("shows-recovery")
                Text(recoveryNote).settingsNote()
                Toggle(isOn: Binding { model.body.showsWeight } set: { model.setWeight($0) }) { Text(.bodyWeight) }
                    .accessibilityIdentifier("shows-weight")
                #if os(iOS)
                    if model.body.showsWeight, HealthScale.isAvailable, !model.isDemo {
                        Toggle(
                            "Read and add weight in Apple Health",
                            isOn: Binding { model.body.usesAppleHealth } set: { isOn in Task { await model.setWeightInAppleHealth(isOn) } })
                        if model.body.usesAppleHealth, !HealthScale().canWrite {
                            Text("Kulvar may not add weights. To change that, open the Health app, tap your picture, then Apps, Kulvar.")
                                .settingsNote()
                        }
                    }
                #endif
                Text("Shows your weight and a goal for it in the plan, and offers a card for the overview. What you enter stays on this device; turning this off only hides it.")
                    .settingsNote()
                switch model.body.problem {
                case .needsPermission:
                    Text("Polar has not allowed this yet. Kulvar asked only for your training when you connected it.")
                    PolarPermissionButton()
                case .failed(let failure): Text(failure.message(for: model.source)).settingsNote()
                case nil: EmptyView()
                }
            }
        }
    }

    private var recoveryNote: LocalizedStringResource {
        switch model.source {
        case .garmin: "Reads sleep, heart rate variability, resting heart rate and steps from Garmin, and shows them on the overview and in the analysis. Turning it off deletes them from this device."
        case .polar: "Reads sleep, heart rate variability and steps from Polar, and shows them on the overview and in the analysis. Turning it off deletes them from this device."
        case .health: "Reads sleep, heart rate variability, resting heart rate and steps from Apple Health, and shows them on the overview and in the analysis. Turning it off deletes them from Kulvar."
        }
    }
}
