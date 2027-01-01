#if os(macOS)
    import Foundation
    import KulvarModel
    import KulvarStorage
    import Observation

    /// The backup folder the person chose, if any, and how the last copy went.
    @MainActor @Observable
    final class Backup {
        enum Status: Equatable { case waiting, done(files: Int), unreachable }

        private(set) var isOn: Bool
        private(set) var folder: URL?
        private(set) var status = Status.waiting

        private static let storageKey = "backupFolder"

        private let settings: UserDefaults

        init(_ place: PersonalPlace) {
            settings = place.settings
            isOn = settings.data(forKey: Self.storageKey) != nil
            guard isOn else { return }
            folder = try? resolve()
            if folder == nil { status = .unreachable }
        }

        /// The sandbox forgets a chosen folder when the app closes. A bookmark brings the permission back.
        func choose(_ url: URL) throws {
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            settings.set(try url.bookmarkData(options: .withSecurityScope), forKey: Self.storageKey)
            isOn = true
            folder = url
            status = .waiting
        }

        /// Stops copying. The files already there stay.
        func turnOff() {
            settings.removeObject(forKey: Self.storageKey)
            isOn = false
            folder = nil
            status = .waiting
        }

        func run(_ activities: [Activity], from archive: FileArchive) async {
            guard isOn else { return }
            do {
                let folder = try resolve()
                self.folder = folder
                let files = try await inBackground {
                    let isScoped = folder.startAccessingSecurityScopedResource()
                    defer { if isScoped { folder.stopAccessingSecurityScopedResource() } }
                    let backup = BackupFolder(folder)
                    _ = try backup.add(activities, from: archive)
                    return try backup.count()
                }
                // Turned off while it was copying.
                if isOn { status = .done(files: files) }
            } catch {
                if isOn { status = .unreachable }
            }
        }

        private func resolve() throws -> URL {
            guard let data = settings.data(forKey: Self.storageKey) else { throw CocoaError(.fileNoSuchFile) }
            var isStale = false
            let url = try URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &isStale)
            if isStale, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                settings.set(try url.bookmarkData(options: .withSecurityScope), forKey: Self.storageKey)
            }
            return url
        }
    }
#endif
