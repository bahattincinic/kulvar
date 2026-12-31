import Foundation
import KulvarStorage

extension AppModel {
    /// Apple Health keeps its workouts itself, and gives them only to an app on the same iPhone.
    var canExportActivities: Bool { session != nil && source != .health }

    /// Puts everything made by hand in one file, and the activities with their recordings if they are wanted.
    func makeTransferFile(withActivities: Bool) async throws -> URL {
        guard let session else { throw CocoaError(.fileNoSuchFile) }
        transferProgress = 0
        defer { transferProgress = nil }
        let folder = URL.temporaryDirectory.appending(path: "Export")
        // The one before it has been saved or sent by now.
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let day = Date.now.formatted(.iso8601.year().month().day())
        let file = folder.appending(path: "Kulvar \(day).\(TransferFile.fileExtension)")
        let takesActivities = withActivities && canExportActivities
        let contents = TransferFile.Contents(
            made: .now, items: PersonalData(model: self).items(Set(PersonalData.Kind.allCases)),
            source: takesActivities ? source.rawValue : nil)
        let activities = takesActivities ? (store: session.store, files: session.files) : nil
        try await Task.detached {
            try await TransferFile.write(contents, activities: activities, to: file) { await self.show($0, of: $1) }
        }.value
        return file
    }

    /// Copies a chosen file, because permission to read it ends soon, and says what is in it.
    func openTransferFile(_ url: URL) async throws -> (file: URL, contents: TransferFile.Contents) {
        try await Task.detached {
            let isOpen = url.startAccessingSecurityScopedResource()
            defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
            let copy = URL.temporaryDirectory.appending(path: "Import-\(UUID().uuidString).\(TransferFile.fileExtension)")
            try FileManager.default.copyItem(at: url, to: copy)
            do { return (copy, try TransferFile.read(copy)) } catch {
                try? FileManager.default.removeItem(at: copy)
                throw error
            }
        }.value
    }

    /// Whether the activities of a file belong with those here. Those of another source would be there twice.
    func canImportActivities(of contents: TransferFile.Contents) -> Bool {
        contents.activityCount > 0 && contents.source == source.rawValue
    }

    /// Returns how many activities are new. Nothing is deleted.
    func importTransferFile(_ file: URL, _ contents: TransferFile.Contents) async throws -> Int {
        guard let session else { throw CocoaError(.fileNoSuchFile) }
        PersonalData(model: self).apply(contents.items)
        guard canImportActivities(of: contents) else { return 0 }
        transferProgress = 0
        defer { transferProgress = nil }
        return try await Task.detached {
            try await TransferFile.addActivities(from: file, to: session.store, session.files) { await self.show($0, of: $1) }
        }.value
    }

    private func show(_ done: Int, of total: Int) { transferProgress = total > 0 ? Double(done) / Double(total) : 0 }
}
