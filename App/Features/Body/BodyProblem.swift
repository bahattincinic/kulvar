import AuthenticationServices
import Charts
import KulvarModel
import KulvarPolar
import KulvarStats
import SwiftUI

/// Says why recovery or weight could not be read, and offers what helps.
struct BodyProblem: View {
    @Environment(PersonalDataStore.self) private var personal
    @Environment(BodyCoordinator.self) private var measures

    var body: some View {
        ForEach(personal.body.problems, id: \.self) { problem in
            Card {
                switch problem {
                case .needsPermission:
                    Text("Polar has not allowed this yet. Kulvar asked only for your training when you connected it.")
                    PolarPermissionButton()
                case .failed(let failure, let place):
                    Text(failure.message(for: place)).foregroundStyle(Theme.secondary)
                    Button("Try again") { measures.refresh() }.buttonStyle(.bordered)
                }
            }
            .accessibilityRegion("body-problem")
        }
    }
}

struct PolarPermissionButton: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(\.webAuthenticationSession) private var webAuthentication
    @State private var isAsking = false
    @State private var hasFailed = false

    var body: some View {
        Button("Allow at Polar") {
            isAsking = true
            Task {
                do {
                    try await sessions.allowMoreOfPolar { page in
                        try await webAuthentication.authenticate(using: page, callbackURLScheme: PolarSignIn.callbackScheme)
                    }
                } catch { hasFailed = true }
                isAsking = false
            }
        }
        .buttonStyle(.bordered)
        .disabled(isAsking)
        .accessibilityIdentifier("allow-polar")
        .alert("Polar did not allow it", isPresented: $hasFailed) {
        } message: {
            Text("Nothing has changed. Your training is still read as before.")
        }
    }
}
