import SwiftUI

/// First launch: ask for the Garmin key, or look around with demo data.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var isConnecting = false
    @State private var failure: SyncFailure?

    private let keyPage = URL(string: "https://connect.garmin.com/app/settings/personalApiToken")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                LaneMark().frame(width: 72, height: 56)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Kulvar").font(.figure(40))
                    Text("Your training, lane by lane.").font(.title3).foregroundStyle(Theme.secondary)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Connect with your own Garmin key").font(.headline)
                    Text("Create a Personal API key in Garmin Connect and paste it here. It is kept in this device's Keychain and sent only to Garmin.")
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Link("Create a key in Garmin Connect", destination: keyPage)
                }
                VStack(alignment: .leading, spacing: 12) {
                    SecureField("Garmin API key", text: $key)
                        .textFieldStyle(.plain)
                        .padding(12)
                        .background(Theme.raised, in: .rect(cornerRadius: 10))
                        .onSubmit(connect)
                        .accessibilityIdentifier("key-field")
                    if let failure {
                        Text(failure == .other ? "The key could not be saved or checked. Try again." : failure.message)
                            .font(.callout)
                            .foregroundStyle(Theme.heart)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("key-error")
                    }
                    HStack(spacing: 12) {
                        Button(action: connect) {
                            Text(isConnecting ? "Checking the key" : "Connect").frame(minWidth: 120)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isConnecting || key.isEmpty)
                        .accessibilityIdentifier("connect")
                        Button("Try with demo data") { model.startDemo() }
                            .accessibilityIdentifier("try-demo")
                    }
                    .controlSize(.large)
                }
            }
            .frame(maxWidth: 440, alignment: .leading)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
    }

    private func connect() {
        guard !isConnecting, !key.isEmpty else { return }
        isConnecting = true
        failure = nil
        Task {
            do { try await model.connect(key: key) } catch { failure = SyncFailure(error) }
            isConnecting = false
        }
    }
}

/// The app's mark: lanes that are also bars.
struct LaneMark: View {
    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height / 5
            VStack(alignment: .leading, spacing: height) {
                lane(Theme.color(.run), 0.72, geometry.size.width, height)
                lane(Theme.color(.ride), 1, geometry.size.width, height)
                lane(Theme.color(.swim), 0.48, geometry.size.width, height)
            }
        }
        .accessibilityHidden(true)
    }

    private func lane(_ color: Color, _ share: Double, _ width: CGFloat, _ height: CGFloat) -> some View {
        Capsule().fill(color).frame(width: width * share, height: height)
    }
}
