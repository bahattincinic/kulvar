import SwiftUI

/// Written at the end, so that typing does not fill the history.
struct PinNote: View {
    @State var text: String
    var isPlaced: Bool
    var save: (String) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Note, such as water or a gel", text: $text)
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .disabled(!isPlaced)
            .onSubmit { save(text) }
            .onChange(of: isFocused) { if !isFocused { save(text) } }
            .accessibilityIdentifier("pin-note")
    }
}

/// Titles where there is room for them, only symbols on a phone.
struct AdaptiveLabels: LabelStyle {
    @Environment(\.isWideLayout) private var isWide

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            if isWide { configuration.title }
        }
        .frame(minHeight: 26)
        .contentShape(.rect)
    }
}

extension LabelStyle where Self == AdaptiveLabels {
    static var adaptive: AdaptiveLabels { AdaptiveLabels() }
}

#if os(iOS)
    import CoreLocation

    /// Goes to where someone is. They are asked the first time, and nothing is kept.
    struct LocationButton: View {
        var go: (CLLocationCoordinate2D) -> Void
        @State private var isLooking = false
        @State private var isRefused = false

        var body: some View {
            Button {
                isLooking = true
            } label: {
                Group { if isLooking { ProgressView() } else { Image(systemName: "location") } }
                    .frame(width: 44, height: 44).background(.regularMaterial, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Where I am")
            .task(id: isLooking) {
                guard isLooking else { return }
                defer { isLooking = false }
                let session = CLServiceSession(authorization: .whenInUse)
                defer { session.invalidate() }
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted { return isRefused = true }
                        if let location = update.location { return go(location.coordinate) }
                    }
                } catch {}
            }
            .alert("Kulvar may not see where you are", isPresented: $isRefused) {
            } message: {
                Text("You can allow it in the Settings app, or search for a place.")
            }
        }
    }
#endif
