import Foundation
import os
import StickyCore

// Adapted from DevNotes Sources/DevNotesSession/FileNoteStore.swift at commit ce64d39
// (https://github.com/jsglazer/DevNotes), decision D12. Changes for dev-sticky: a synchronous
// `NoteStore` interface (so quit and background saves never wait on another task), a base-checked
// `write` that every save goes through, whole-file text (frontmatter + body), and a cache of file texts instead of summaries.

/// One Markdown file per note in the notes folder: the app's iCloud container `Documents/` in
/// production (D6), a temp folder in tests.
///
/// Every read and write is wrapped in `NSFileCoordinator`, as Apple requires for files in an iCloud
/// container. A save checks the file still holds what was loaded and writes inside ONE coordinated
/// write, so a remote edit cannot land between the check and the write; a failed check throws
/// `changedOnDisk` and becomes a conflict, never an overwrite.
public final class FileNoteStore: NoteStore {
    public let directory: URL
    public let isUbiquitous: Bool
    private let useSystemTrash: Bool
    /// The text of each file as last listed, so that a refresh reads only what changed.
    private let known = OSAllocatedUnfairLock<[URL: KnownFile]>(initialState: [:])

    private struct KnownFile {
        let modifiedAt: Date
        let size: Int
        let text: String
    }

    public static let recoverableDays = 30

    /// A hidden folder in the notes folder that deleted notes move to when there is no system
    /// Trash (iOS). It syncs with the notes; entries older than 30 days are purged on the next delete.
    public var recoverableDirectory: URL {
        directory.appendingPathComponent(".Recently Deleted", isDirectory: true)
    }

    public init(directory: URL, isUbiquitous: Bool = false, useSystemTrash: Bool = false) {
        self.directory = directory
        self.isUbiquitous = isUbiquitous
        self.useSystemTrash = useSystemTrash
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func url(for id: NoteID) -> URL {
        // keep only the last path component: an id can never address a file outside the folder
        directory.appendingPathComponent((id.rawValue as NSString).lastPathComponent)
    }

    // MARK: - Listing

    public func list() throws -> NoteListing {
        var keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        if isUbiquitous { keys.insert(.ubiquitousItemDownloadingStatusKey) }
        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [])
        } catch {
            throw NoteStoreError.listingFailed(error.localizedDescription)
        }
        var files: [NoteFile] = []
        var pending: Set<NoteID> = []
        let old = known.withLock { $0 }
        var new: [URL: KnownFile] = [:]
        for fileURL in contents {
            let name = fileURL.lastPathComponent
            if let placeholder = Self.noteName(fromPlaceholder: name) {
                pending.insert(NoteID(placeholder))
                continue
            }
            guard name.hasPrefix(".") == false, fileURL.pathExtension == "md" else { continue }
            let values = try? fileURL.resourceValues(forKeys: keys)
            if values?.ubiquitousItemDownloadingStatus == .notDownloaded {
                pending.insert(NoteID(name))
                continue
            }
            // iCloud may hold a newer version of a file that is not `.current`; only reading fetches it.
            let isCurrent = isUbiquitous == false || values?.ubiquitousItemDownloadingStatus == .current
            let unchanged = old[fileURL].flatMap { isCurrent && $0.modifiedAt == values?.contentModificationDate && $0.size == values?.fileSize ? $0 : nil }
            guard let text = try? unchanged?.text ?? coordinatedRead(fileURL) else {
                pending.insert(NoteID(name))
                continue
            }
            // The date is from before the read, so a change during it is read again next time.
            if let modifiedAt = values?.contentModificationDate, let size = values?.fileSize {
                new[fileURL] = KnownFile(modifiedAt: modifiedAt, size: size, text: text)
            }
            files.append(NoteFile(id: NoteID(name), text: text, modifiedAt: values?.contentModificationDate ?? .distantPast))
        }
        known.withLock { [new] in $0 = new }
        files.sort { ($0.modifiedAt, $0.id) > ($1.modifiedAt, $1.id) }
        return NoteListing(files: files, pending: pending.subtracting(files.map(\.id)))
    }

    /// `.Name.md.icloud` → `Name.md`: the placeholder iCloud keeps for a file not downloaded yet.
    static func noteName(fromPlaceholder name: String) -> String? {
        guard name.hasPrefix("."), name.hasSuffix(".md.icloud") else { return nil }
        let inner = String(name.dropFirst().dropLast(".icloud".count))
        return inner.isEmpty ? nil : inner
    }

    // MARK: - Reading and writing

    public func read(_ id: NoteID) throws -> String {
        let fileURL = url(for: id)
        guard FileManager.default.fileExists(atPath: fileURL.path), let text = try? coordinatedRead(fileURL) else {
            throw NoteStoreError.notFound(id)
        }
        return text
    }

    public func create(_ id: NoteID, text: String) throws {
        let data = Data(text.utf8)
        try coordinatedWrite(url(for: id)) { url in
            if FileManager.default.fileExists(atPath: url.path) { throw NoteStoreError.alreadyExists(id) }
            try data.write(to: url, options: [.atomic])
        }
    }

    public func write(_ id: NoteID, text: String, expected: String) throws {
        let data = Data(text.utf8)
        try coordinatedWrite(url(for: id)) { url in
            if FileManager.default.fileExists(atPath: url.path) {
                let current = try String(contentsOf: url, encoding: .utf8)
                if current != expected { throw NoteStoreError.changedOnDisk(id, current: current) }
            }
            try data.write(to: url, options: [.atomic])
        }
    }

    /// Runs `body` inside one coordinated write of `fileURL`. Errors from `body` pass through;
    /// anything else becomes `writeFailed`.
    private func coordinatedWrite(_ fileURL: URL, options: NSFileCoordinator.WritingOptions = .forMerging, _ body: (URL) throws -> Void) throws {
        var outcome: Error?
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: fileURL, options: options, error: &coordinationError) { url in
            do {
                try body(url)
            } catch let error as NoteStoreError {
                outcome = error
            } catch {
                outcome = NoteStoreError.writeFailed(error.localizedDescription)
            }
        }
        if let coordinationError { throw NoteStoreError.writeFailed(coordinationError.localizedDescription) }
        if let outcome { throw outcome }
    }

    private func coordinatedRead(_ fileURL: URL) throws -> String {
        var result: Result<String, Error> = .failure(CocoaError(.fileReadUnknown))
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: fileURL, options: [], error: &coordinationError) { url in
            result = Result { try String(contentsOf: url, encoding: .utf8) }
        }
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    // MARK: - Deleting

    public func delete(_ id: NoteID) throws {
        let fileURL = url(for: id)
        guard FileManager.default.fileExists(atPath: fileURL.path) else { throw NoteStoreError.notFound(id) }
        let recoverable = recoverableDirectory
        let trash = useSystemTrash
        try coordinatedWrite(fileURL, options: .forDeleting) { url in
            let manager = FileManager.default
            if trash, (try? manager.trashItem(at: url, resultingItemURL: nil)) != nil { return }
            try manager.createDirectory(at: recoverable, withIntermediateDirectories: true)
            let stamp = Int(Date().timeIntervalSince1970)
            let base = (url.lastPathComponent as NSString).deletingPathExtension
            try manager.moveItem(at: url, to: recoverable.appendingPathComponent("\(base) (deleted \(stamp)).md"))
        }
        purgeRecoverable(olderThan: Date().addingTimeInterval(-Double(Self.recoverableDays) * 86_400))
    }

    /// Removes recoverable copies deleted before `cutoff`, going by the `(deleted <stamp>)` in each name.
    func purgeRecoverable(olderThan cutoff: Date) {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: recoverableDirectory, includingPropertiesForKeys: nil) else { return }
        for entry in entries {
            guard let deletedAt = Self.deletionDate(inRecoverableName: entry.lastPathComponent), deletedAt < cutoff else { continue }
            try? FileManager.default.removeItem(at: entry)
        }
    }

    /// `Name (deleted 1764400000).md` → that date.
    static func deletionDate(inRecoverableName name: String) -> Date? {
        guard let open = name.range(of: "(deleted ", options: .backwards),
              let close = name.range(of: ")", range: open.upperBound ..< name.endIndex),
              let seconds = TimeInterval(name[open.upperBound ..< close.lowerBound]) else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    // MARK: - iCloud conflict versions

    public func conflictVersions(for id: NoteID) -> [NoteConflictVersion] {
        let fileURL = url(for: id)
        let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: fileURL) ?? []
        return versions.compactMap { version in
            guard let text = try? String(contentsOf: version.url, encoding: .utf8) else { return nil }
            return NoteConflictVersion(
                token: Self.token(for: version),
                text: text,
                modifiedAt: version.modificationDate ?? .distantPast,
                deviceName: version.localizedNameOfSavingComputer ?? "Other device"
            )
        }.sorted { ($0.modifiedAt, $0.token) < ($1.modifiedAt, $1.token) }
    }

    public func resolveConflictVersion(for id: NoteID, token: String) {
        let fileURL = url(for: id)
        let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: fileURL) ?? []
        for version in versions where Self.token(for: version) == token {
            version.isResolved = true
        }
        let remaining = NSFileVersion.unresolvedConflictVersionsOfItem(at: fileURL)?.count ?? 0
        guard ConflictVersionPlan.mayRemoveStoredVersions(unresolvedRemaining: remaining) else { return }
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: fileURL, options: [], error: &coordinationError) { url in
            try? NSFileVersion.removeOtherVersionsOfItem(at: url)
        }
    }

    private static func token(for version: NSFileVersion) -> String {
        let stamp = version.modificationDate?.timeIntervalSince1970 ?? 0
        return "\(stamp)|\(version.localizedNameOfSavingComputer ?? "")|\(version.url.lastPathComponent)"
    }
}
