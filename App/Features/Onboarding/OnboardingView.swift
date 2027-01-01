import SwiftUI

/// First launch: choose where the training comes from, or look around with demo data.
struct OnboardingView: View {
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
                #if os(iOS)
                    HealthChoice()
                    Divider()
                #endif
                GarminKeyForm(offersDemo: true)
                Divider()
                PolarChoice()
            }
            .frame(maxWidth: 440, alignment: .leading)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        #if os(macOS)
            .defaultScrollAnchor(.center)
        #endif
    }
}

/// Asks for a Garmin key, on the first screen and when the source is changed.
private struct GarminKeyForm: View {
    var offersDemo = false
    var onConnected: () -> Void = {}
    @Environment(SessionStore.self) private var sessions
    @State private var key = ""
    @State private var isConnecting = false
    @State private var failure: SyncFailure?

    private let keyPage = URL(string: "https://connect.garmin.com/app/settings/personalApiToken")!

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Connect with your own Garmin key").font(.headline)
                Text("Create a Personal API key in Garmin Connect and paste it here. It is kept in this device's Keychain and sent only to Garmin.")
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Link("Create a key in Garmin Connect", destination: keyPage).fontWeight(.medium).foregroundStyle(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 12) {
                ReplacementNote(source: .garmin)
                SecureField("Garmin API key", text: $key)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Theme.card, in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
                    .onSubmit(connect)
                    .accessibilityIdentifier("key-field")
                if let failure {
                    Text(failure == .other ? "The key could not be saved or checked. Try again." : failure.message(for: .garmin))
                        .font(.callout)
                        .foregroundStyle(Theme.heart)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("key-error")
                }
                HStack(spacing: 12) {
                    Button(action: connect) {
                        Text(isConnecting ? "Checking the key" : "Connect").foregroundStyle(.white).frame(minWidth: 120)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isConnecting || key.isEmpty)
                    .accessibilityIdentifier("connect")
                    if offersDemo {
                        Button("Try with demo data") { Task { await sessions.startDemo() } }
                            .accessibilityIdentifier("try-demo")
                    }
                }
                .controlSize(.large)
            }
        }
    }

    private func connect() {
        guard !isConnecting, !key.isEmpty else { return }
        isConnecting = true
        failure = nil
        Task {
            do {
                try await sessions.connect(key: key)
                onConnected()
            } catch { failure = SyncFailure(error) }
            isConnecting = false
        }
    }
}

/// The key form by itself, for someone who comes from another source.
struct GarminSetup: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                GarminKeyForm { dismiss() }
                    .frame(maxWidth: 480, alignment: .leading)
                    .padding(24)
                    .frame(maxWidth: .infinity)
            }
            .background(Theme.background)
            .navigationTitle("Set up Garmin")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        #if os(macOS)
            .frame(width: 540, height: 380)
        #endif
    }
}

#if os(iOS)
    private struct HealthChoice: View {
        @Environment(SessionStore.self) private var sessions
        @State private var isConnecting = false
        @State private var hasFailed = false

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                Text("Use Apple Health").font(.headline)
                Text("Shows the workouts of your Apple Watch and of every app that saves to Apple Health. No key and no account, and nothing leaves this device.")
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: connect) {
                    Label("Connect Apple Health", systemImage: "heart.fill").foregroundStyle(.white).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isConnecting)
                .accessibilityIdentifier("connect-health")
                if hasFailed {
                    Text("Apple Health could not be opened. Try again.").font(.callout).foregroundStyle(Theme.heart)
                }
            }
        }

        private func connect() {
            isConnecting = true
            hasFailed = false
            Task {
                do { try await sessions.connectHealth() } catch { hasFailed = true }
                isConnecting = false
            }
        }
    }
#endif
