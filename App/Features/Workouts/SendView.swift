import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI
import UniformTypeIdentifiers

#if os(iOS)
    import WorkoutKit
#endif

/// Where a workout can go. Kulvar makes the file and says what to do with it, because none of these let an app in for free.
private enum Place: String, CaseIterable, Identifiable {
    case watch, garmin, garminCable, polar, trainingPeaks, zwift, text, gpx, kulvar

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .watch: "Apple Watch"
        case .garmin: "Garmin Connect"
        case .garminCable: "Garmin by cable"
        case .polar: "Polar Flow"
        case .trainingPeaks: "TrainingPeaks"
        case .zwift: "Zwift"
        case .text: "As text"
        case .gpx: "Other apps"
        case .kulvar: "Someone with Kulvar"
        }
    }

    var symbol: String {
        switch self {
        case .watch: "applewatch"
        case .garmin, .polar: "map"
        case .garminCable: "cable.connector"
        case .trainingPeaks: "chart.bar.xaxis"
        case .zwift: "bicycle"
        case .text: "text.alignleft"
        case .gpx: "point.topleft.down.to.point.bottomright.curvepath"
        case .kulvar: "person.2"
        }
    }

    @MainActor func takes(_ workout: Workout) -> Bool {
        switch self {
        case .watch:
            #if os(iOS)
                UIDevice.current.userInterfaceIdiom == .phone && workout.route == nil
            #else
                false
            #endif
        case .garmin, .polar, .gpx: workout.route != nil
        case .garminCable: WorkoutFIT.supports(workout)
        case .trainingPeaks, .zwift: ZWO.supports(workout)
        case .text: workout.route == nil
        case .kulvar: true
        }
    }

    var type: UTType {
        switch self {
        case .garmin, .polar, .gpx: .gpx
        case .garminCable: .fit
        case .trainingPeaks, .zwift: .zwo
        default: .kulvarWorkout
        }
    }

    var steps: [LocalizedStringResource] {
        switch self {
        case .watch: ["Look at the preview and tap Add to Watch.", "Open the Workout app on your watch. It is with the sport it belongs to."]
        case .garmin:
            [
                "Save the file.", "Open connect.garmin.com in a browser and go to Training & Planning, then Courses.",
                "Choose Import and pick the file.", "Send the course to your device from its page.",
            ]
        case .garminCable:
            [
                "Save the file.", "Connect your watch or bike computer to a computer with its cable.", "Copy the file into the folder GARMIN/NewFiles.",
                "Unplug it. The workout is with your other workouts. On a Mac, newer watches need an app that can open their storage.",
            ]
        case .polar:
            [
                "Save the file.", "Open flow.polar.com in a browser and click Favourites at the top right.", "Choose Import route and pick the file.",
                "Sync your watch.",
            ]
        case .trainingPeaks:
            [
                "Save the file.", "Open TrainingPeaks in a browser and go to your workout library.",
                "Click the three dots next to a folder, choose Import Workout and pick the file.",
                "Drag it onto a day. From there it goes to your Garmin or Polar if they are connected.",
            ]
        case .zwift:
            [
                "Save the file.", "On the computer you ride with, put it into Documents/Zwift/Workouts and the folder with your number.",
                "Start Zwift again. It is with your custom workouts.",
            ]
        case .text: ["Copy it, then paste it where your coach or your calendar takes text."]
        case .gpx: ["Komoot, Strava, Wahoo, COROS and Suunto take GPX files as well."]
        case .kulvar: ["Send the file. It opens in Kulvar on an iPhone, an iPad or a Mac."]
        }
    }
}

struct SendView: View {
    var workout: Workout
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Place.allCases.filter { $0.takes(workout) }) { place in
                    NavigationLink(value: place) {
                        Label {
                            Text(place.title)
                        } icon: {
                            Image(systemName: place.symbol).foregroundStyle(Theme.accent)
                        }.padding(.vertical, 4)
                    }
                    .accessibilityIdentifier("send-\(place.rawValue)")
                }
            }
            .navigationDestination(for: Place.self) { PlaceView(place: $0, workout: workout) }
            .navigationTitle("Where should it go?")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("send-done") } }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
            .frame(width: 520, height: 480)
        #endif
        .accessibilityIdentifier("screen-send")
    }
}

private struct PlaceView: View {
    var place: Place
    var workout: Workout
    @Environment(PersonalDataStore.self) private var personal
    @State private var isExporting = false
    @State private var hasFailed = false
    @State private var isCopied = false
    @State private var showsPreview = false

    var body: some View {
        let file = data
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                NumberedSteps(steps: place.steps.map { String(localized: $0) })
                if place == .text {
                    Text(text).font(.callout).textSelection(.enabled).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.raised.opacity(0.6), in: .rect(cornerRadius: 12))
                }
                switch place {
                case .watch: action("Open preview", "applewatch") { showsPreview = true }
                case .text:
                    action(isCopied ? "Copied" : "Copy", isCopied ? "checkmark" : "doc.on.doc") {
                        copy(text)
                        isCopied = true
                    }
                default:
                    action("Save file…", "square.and.arrow.down") { if file == nil { hasFailed = true } else { isExporting = true } }
                    if let shared {
                        ShareLink(item: shared) { Label("Share…", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 30) }.buttonStyle(.bordered)
                    }
                }
            }
            .padding(20)
        }
        .background(Theme.background)
        .navigationTitle(Text(place.title))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .modifier(WatchPreview(workout: workout, athlete: personal.workouts.athlete, isPresented: $showsPreview))
        #endif
        .fileExporter(isPresented: $isExporting, document: file.map { ExportedFile(data: $0, type: place.type) }, contentType: place.type, defaultFilename: name) {
            if case .failure = $0 { hasFailed = true }
        }
        .alert("The file could not be saved", isPresented: $hasFailed) {}
        .accessibilityIdentifier("screen-place")
    }

    private func action(_ title: LocalizedStringResource, _ symbol: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
            }.fontWeight(.semibold).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("send-action")
    }

    /// Characters that a file system or a watch cannot take are left out.
    private var name: String {
        let name = workout.title.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|")).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Kulvar" : String(name.prefix(60))
    }

    private var data: Data? {
        switch place {
        // The most points the older watches keep.
        case .polar: workout.route?.gpx(name: workout.title, sport: workout.sport, most: 500)
        case .garmin, .gpx: workout.route?.gpx(name: workout.title, sport: workout.sport)
        case .garminCable: WorkoutFIT.data(for: workout)
        case .trainingPeaks, .zwift: ZWO.data(for: workout, athlete: personal.workouts.athlete)
        case .kulvar: try? WorkoutFiles.data(for: workout)
        case .watch, .text: nil
        }
    }

    /// In the temporary folder, where the system clears it away.
    private var shared: URL? {
        guard let data else { return nil }
        let ending = place.type == .kulvarWorkout ? WorkoutFiles.ownExtension : place.type == .gpx ? "gpx" : place.type == .zwo ? "zwo" : "fit"
        let url = URL.temporaryDirectory.appending(path: "\(name).\(ending)")
        return (try? data.write(to: url, options: .atomic)) == nil ? nil : url
    }

    private var text: String {
        let athlete = personal.workouts.athlete
        var lines = [workout.title]
        for block in workout.blocks {
            let steps = block.steps.map { step in
                [
                    "\(step.length.text(workout.sport)) \(step.drill.flatMap { DrillLibrary[$0]?.name.local } ?? String(localized: step.kind.title))",
                    step.target.text(workout.sport, athlete: athlete), step.note.isEmpty ? nil : step.note,
                ].compactMap { $0 }.joined(separator: ", ")
            }
            lines.append(block.repeats > 1 ? "\(block.repeats) × (\(steps.joined(separator: " + ")))" : steps.joined(separator: "\n"))
        }
        lines += workout.exercises.map { "\(ExerciseLibrary[$0.exercise]?.name ?? "–"): \($0.sentence(used: nil))" }
        if !workout.note.isEmpty { lines.append(workout.note) }
        return lines.joined(separator: "\n")
    }

    private func copy(_ text: String) {
        #if os(iOS)
            UIPasteboard.general.string = text
        #else
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

#if os(iOS)
    /// Apple's own page, which sends the workout to the watch.
    private struct WatchPreview: ViewModifier {
        var workout: Workout
        var athlete: Athlete
        @Binding var isPresented: Bool

        func body(content: Content) -> some View { content.workoutPreview(workout.plan(for: athlete), isPresented: $isPresented) }
    }
#endif
