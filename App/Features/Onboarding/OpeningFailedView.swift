import SwiftUI

/// The training is on this device and could not be opened, as with a full disk or a Keychain that does not answer.
struct OpeningFailedView: View {
    @Environment(SessionStore.self) private var sessions

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "externaldrive.badge.exclamationmark").font(.system(size: 40)).foregroundStyle(Theme.secondary)
            Text("Your training could not be opened").font(.title3.weight(.semibold))
            Text("Nothing was deleted. Check that there is enough space on this device, then try again.")
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
            Button("Try again") { Task { await sessions.start() } }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("open-again")
            Button("Connect again…") { sessions.giveUpOpening() }
        }
        .frame(maxWidth: 360)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
