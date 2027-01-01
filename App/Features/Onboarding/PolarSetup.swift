import AuthenticationServices
import KulvarPolar
import SwiftUI

/// The first screen's way in for people who train with a Polar watch.
struct PolarChoice: View {
    @State private var isSettingUp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Use Polar").font(.headline)
            Text("Reads your training from Polar Flow with a free client of your own. Setting it up takes about five minutes, once.")
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                isSettingUp = true
            } label: {
                Text("Set up Polar").frame(minWidth: 120)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("set-up-polar")
        }
        .sheet(isPresented: $isSettingUp) { PolarSetup() }
    }
}

/// Everything Polar asks for, step by step, and the permission page at the end.
struct PolarSetup: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var webAuthentication
    @State private var clientID = ""
    @State private var secret = ""
    @State private var isConnecting = false
    @State private var hasCopied = false
    @State private var problem: LocalizedStringResource?

    private let adminPage = URL(string: "https://admin.polaraccesslink.com")!
    private var isComplete: Bool { !clientID.isEmpty && !secret.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    step(1, "Open Polar's page for clients") {
                        Text("Sign in with the account you use in Polar Flow. A client is Polar's word for an app that may read your training.")
                        Link("Open admin.polaraccesslink.com", destination: adminPage).fontWeight(.medium).foregroundStyle(Theme.accent)
                    }
                    step(2, "Create a client") {
                        Text("Name it Kulvar and describe it as you like, for example “My own training app”. Where it asks for a redirect URL, paste this address:")
                        HStack(spacing: 10) {
                            Text(verbatim: PolarSignIn.redirectURL.absoluteString)
                                .font(.footnote.monospaced())
                                .foregroundStyle(Theme.text)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button(action: copy) {
                                Label(hasCopied ? "Copied" : "Copy", systemImage: hasCopied ? "checkmark" : "doc.on.doc")
                                    .labelStyle(.iconOnly)
                                    .frame(width: 28, height: 28)
                                    .contentShape(.rect)
                            }
                            .accessibilityIdentifier("copy-redirect")
                        }
                        .padding(12)
                        .background(Theme.card, in: .rect(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
                    }
                    step(3, "Paste what Polar shows you") {
                        field { TextField("Client ID", text: $clientID).accessibilityIdentifier("polar-id") }
                        // Not a `SecureField`: next to an ID, iOS takes it for a login and asks to save a password.
                        field { TextField("Client secret", text: $secret).accessibilityIdentifier("polar-secret") }
                        Text("Both are kept in this device's Keychain and sent only to Polar.")
                    }
                    step(4, "Allow access") {
                        Text("Polar asks whether Kulvar may read your training. Say yes, and you are done.")
                        ReplacementNote(source: .polar)
                        if let problem {
                            Text(problem).foregroundStyle(Theme.heart).accessibilityIdentifier("polar-error")
                        }
                        Button(action: connect) {
                            Text(isConnecting ? "Connecting" : "Connect Polar").foregroundStyle(.white).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(isConnecting || !isComplete)
                        .accessibilityIdentifier("connect-polar")
                    }
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background)
            .navigationTitle("Set up Polar")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .scrollDismissesKeyboard(.interactively)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        #if os(macOS)
            .frame(width: 540, height: 640)
        #endif
    }

    private func step(_ number: Int, _ title: LocalizedStringResource, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(verbatim: "\(number)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Theme.brand, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline).foregroundStyle(Theme.text).padding(.top, 2)
                content()
            }
            .font(.callout)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func field(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            #if os(iOS)
                .textInputAutocapitalization(.never)
            #endif
            .foregroundStyle(Theme.text)
            .padding(12)
            .background(Theme.card, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
    }

    private func copy() {
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(PolarSignIn.redirectURL.absoluteString, forType: .string)
        #else
            UIPasteboard.general.string = PolarSignIn.redirectURL.absoluteString
        #endif
        hasCopied = true
    }

    private func connect() {
        guard !isConnecting, isComplete else { return }
        isConnecting = true
        problem = nil
        Task {
            do {
                try await sessions.connectPolar(clientID: clientID, secret: secret) { page in
                    try await webAuthentication.authenticate(using: page, callbackURLScheme: PolarSignIn.callbackScheme)
                }
                // The settings of a Mac stay open, with this on top of them.
                dismiss()
            } catch {
                problem = explanation(of: error)
            }
            isConnecting = false
        }
    }

    private func explanation(of error: any Error) -> LocalizedStringResource? {
        if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin || error as? PolarError == .declined {
            return "Access was not allowed. If Polar showed an error instead, check the client ID and the redirect URL."
        }
        switch SyncFailure(error) {
        case .invalidKey: return "Polar did not accept these. Check the client ID and the secret, and that the redirect URL is exactly the one above."
        case .offline: return SyncFailure.offline.message(for: .polar)
        case .rateLimited: return SyncFailure.rateLimited.message(for: .polar)
        case .other: return "Polar gave an answer Kulvar does not understand. Try again."
        }
    }
}
