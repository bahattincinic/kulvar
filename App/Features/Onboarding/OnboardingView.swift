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
                VStack(alignment: .leading, spacing: 6) {
                    KMark().fill(Theme.brand).frame(width: 54, height: 48)
                    Spacer()
                    Text("Kulvar").font(.figure(36)).tracking(-1)
                    Text("Your training, lane by lane.").foregroundStyle(.white.opacity(0.85))
                }
                .foregroundStyle(.white)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: 210, alignment: .leading)
                .background { TrackBackground() }
                .clipShape(.rect(cornerRadius: Theme.corner))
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
                        .background(Theme.card, in: .rect(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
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
