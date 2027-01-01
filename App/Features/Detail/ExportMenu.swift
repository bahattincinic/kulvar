import KulvarFIT
import KulvarModel
import KulvarStats
import KulvarStorage
import SwiftUI
import UniformTypeIdentifiers

/// Takes the activity elsewhere: as a picture on an iPhone or iPad, as the original file, or as GPX when there is a route.
struct ExportMenu: View {
    var activity: Activity
    /// Nil while the recording loads, and when there is none.
    var track: Track?
    var profile: TrackProfile?
    @Environment(SessionStore.self) private var sessions
    @Environment(TrainingStore.self) private var training
    @State private var document: ExportedFile?
    @State private var isExporting = false
    @State private var hasFailed = false
    #if os(iOS)
        @State private var isSharing = false
    #endif

    var body: some View {
        Menu("Export", systemImage: "square.and.arrow.up") {
            #if os(iOS)
                Button("Share picture…", systemImage: "photo") { isSharing = true }.accessibilityIdentifier("share-picture")
            #endif
            if let track, profile?.hasRoute == true {
                Button("GPX for other apps") {
                    export(GPXWriter.data(for: track, name: activity.name, sport: activity.sport), .gpx)
                }
            }
            if track != nil, sessions.source == .garmin {
                Button("Original FIT file") { export(training.file(for: activity), .fit) }
            }
        }
        .accessibilityIdentifier("export")
        #if os(iOS)
            .sheet(isPresented: $isSharing) { ActivityShareSheet(activity: activity, profile: profile) }
        #endif
        .fileExporter(
            isPresented: $isExporting, document: document, contentType: document?.type ?? .data,
            defaultFilename: BackupFolder.fileName(for: activity).replacing(".fit", with: "")
        ) { result in
            if case .failure = result { hasFailed = true }
        }
        .alert("The file could not be saved", isPresented: $hasFailed) {}
    }

    private func export(_ data: Data?, _ type: UTType) {
        guard let data else { return hasFailed = true }
        document = ExportedFile(data: data, type: type)
        isExporting = true
    }
}

struct ExportedFile: FileDocument {
    static let readableContentTypes: [UTType] = []
    static let writableContentTypes: [UTType] = [.gpx, .fit, .zwo, .kulvarWorkout]

    var data: Data
    var type: UTType

    init(data: Data, type: UTType) {
        self.data = data
        self.type = type
    }

    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

extension UTType {
    static let gpx = UTType(filenameExtension: "gpx", conformingTo: .data) ?? .data
    static let zwo = UTType(filenameExtension: "zwo", conformingTo: .data) ?? .data
    static let kulvarBackup = UTType(exportedAs: "app.kulvar.backup")
    static let kulvarWorkout = UTType(exportedAs: "app.kulvar.workout")
    static let fit = UTType(filenameExtension: "fit", conformingTo: .data) ?? .data
}
