import Foundation
import KulvarStorage
import KulvarWorkouts
import Observation

/// Takes training and everything made by hand to a file and back.
@MainActor @Observable
final class TransferService {
    /// How far an export or import is, while there is one.
    private(set) var progress: Double?

    private let sessions: SessionStore
    private let personal: PersonalDataStore
    private let router: AppRouter
    private let data: () -> PersonalData?
    private static let folder = URL.temporaryDirectory.appending(path: "Export")

    init(sessions: SessionStore, personal: PersonalDataStore, router: AppRouter, data: @escaping () -> PersonalData?) {
        self.sessions = sessions
        self.personal = personal
        self.router = router
        self.data = data
    }

    /// Deletes the last export, which the person has saved or sent by now.
    func deleteExport() { try? FileManager.default.removeItem(at: Self.folder) }

    /// Apple Health keeps its workouts itself, and gives them only to an app on the same iPhone.
    var canExportActivities: Bool { sessions.session != nil && sessions.source != .health }

    /// Puts everything made by hand in one file, and the activities with their recordings if they are wanted.
    func makeTransferFile(withActivities: Bool) async throws -> URL {
        guard let session = sessions.session, let data = data() else { throw CocoaError(.fileNoSuchFile) }
        progress = 0
        defer { progress = nil }
        deleteExport()
        let folder = Self.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let day = Date.now.formatted(.iso8601.year().month().day())
        let file = folder.appending(path: "Kulvar \(day).\(TransferFile.fileExtension)")
        let takesActivities = withActivities && canExportActivities
        let contents = TransferFile.Contents(
            made: .now, items: data.items(Set(PersonalData.Kind.allCases)),
            source: takesActivities ? session.source.rawValue : nil)
        let activities = takesActivities ? (store: session.store, files: session.files) : nil
        try await inBackground {
            try await TransferFile.write(contents, activities: activities, to: file) { await self.show($0, of: $1) }
        }
        return file
    }

    /// Copies a chosen file, because permission to read it ends soon, and says what is in it.
    func openTransferFile(_ url: URL) async throws -> (file: URL, contents: TransferFile.Contents) {
        try await inBackground {
            let isOpen = url.startAccessingSecurityScopedResource()
            defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
            let copy = URL.temporaryDirectory.appending(path: "Import-\(UUID().uuidString).\(TransferFile.fileExtension)")
            try FileManager.default.copyItem(at: url, to: copy)
            do { return (copy, try TransferFile.read(copy)) } catch {
                try? FileManager.default.removeItem(at: copy)
                throw error
            }
        }
    }

    /// Whether the activities of a file belong with those here. Those of another source would be there twice.
    func canImportActivities(of contents: TransferFile.Contents) -> Bool {
        contents.activityCount > 0 && contents.source == sessions.source.rawValue
    }

    /// Returns how many activities are new. Nothing is deleted.
    func importTransferFile(_ file: URL, _ contents: TransferFile.Contents) async throws -> Int {
        guard let session = sessions.session, let data = data() else { throw CocoaError(.fileNoSuchFile) }
        data.apply(contents.items)
        guard canImportActivities(of: contents) else { return 0 }
        progress = 0
        defer { progress = nil }
        return try await inBackground {
            try await TransferFile.addActivities(from: file, to: session.store, session.files) { await self.show($0, of: $1) }
        }
    }

    private func show(_ done: Int, of total: Int) { progress = total > 0 ? Double(done) / Double(total) : 0 }

    /// Reads a file someone chose or sent, and keeps what is in it.
    func receive(_ url: URL) async throws {
        let isOpen = url.startAccessingSecurityScopedResource()
        defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
        // Nothing with a workout in it is that large.
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 60_000_000 else { throw WorkoutFiles.Failure.unknown }
        let data = try Data(contentsOf: url), name = url.lastPathComponent
        var workout = try await inBackground { try WorkoutFiles.workout(from: data, name: name) }
        if let route = workout.route {
            workout.route?.points = await personal.workouts.finder.withHeights(route.points)
            if route.terrain == nil { workout.route?.terrain = workout.sport == .ride ? .road : .run }
        }
        personal.workouts.save(workout)
        router.showWorkout(workout.id)
    }
}
