import KulvarFIT
import KulvarModel
import KulvarStorage
import SwiftUI
import UniformTypeIdentifiers

/// Saves the activity for another app: the original file, or GPX when there is a route.
struct ExportMenu: View {
    var activity: Activity
    var track: Track
    var hasRoute: Bool
    @Environment(AppModel.self) private var model
    @State private var document: ExportedFile?
    @State private var isExporting = false
    @State private var hasFailed = false

    var body: some View {
        Menu("Export", systemImage: "square.and.arrow.up") {
            if hasRoute {
                Button("GPX for other apps") {
                    export(GPXWriter.data(for: track, name: activity.name, sport: activity.sport), .gpx)
                }
            }
            Button("Original FIT file") { export(model.file(for: activity), .fit) }
        }
        .accessibilityIdentifier("export")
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

private struct ExportedFile: FileDocument {
    static let readableContentTypes: [UTType] = []
    static let writableContentTypes: [UTType] = [.gpx, .fit]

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
    fileprivate static let gpx = UTType(filenameExtension: "gpx", conformingTo: .data) ?? .data
    fileprivate static let fit = UTType(filenameExtension: "fit", conformingTo: .data) ?? .data
}
