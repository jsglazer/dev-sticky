import Foundation
import StickyCore

/// Errors from a note store.
public enum NoteStoreError: Error, Equatable, Sendable {
    case notFound(NoteID)
    case alreadyExists(NoteID)
    /// The file no longer holds what was loaded: the save was refused, nothing was written.
    case changedOnDisk(NoteID, current: String)
    case listingFailed(String)
    case writeFailed(String)
}

/// One note file found in the notes folder.
public struct NoteFile: Equatable, Sendable {
    public var id: NoteID
    public var text: String
    public var modifiedAt: Date

    public init(id: NoteID, text: String, modifiedAt: Date) {
        self.id = id
        self.text = text
        self.modifiedAt = modifiedAt
    }
}

/// The notes folder's contents. `pending` are notes that exist but cannot be read yet (an iCloud
/// placeholder not downloaded, a file mid-write).
public struct NoteListing: Equatable, Sendable {
    public var files: [NoteFile]
    public var pending: Set<NoteID>

    public init(files: [NoteFile], pending: Set<NoteID> = []) {
        self.files = files
        self.pending = pending
    }
}

/// An iCloud conflict version of a note (`NSFileVersion`), read into memory.
public struct NoteConflictVersion: Equatable, Sendable {
    public var token: String
    public var text: String
    public var modifiedAt: Date
    public var deviceName: String

    public init(token: String, text: String, modifiedAt: Date, deviceName: String) {
        self.token = token
        self.text = text
        self.modifiedAt = modifiedAt
        self.deviceName = deviceName
    }
}

/// Every note read and write goes through this interface (builder constraint), so sessions and the
/// library are tested against a temp folder or a fake. Calls are synchronous: the quit and
/// background saves run straight from Swift state and wait on nothing else.
public protocol NoteStore: AnyObject, Sendable {
    func list() throws -> NoteListing
    func read(_ id: NoteID) throws -> String
    /// Creates a new note file; fails if one with this id exists.
    func create(_ id: NoteID, text: String) throws
    /// Writes `text` only if the file still holds `expected` (checked inside the same coordinated
    /// write). A mismatch throws `changedOnDisk` and writes nothing. A file deleted meanwhile is
    /// written again, so an edit is never lost to a remote delete.
    func write(_ id: NoteID, text: String, expected: String) throws
    /// Recoverable delete (Trash on macOS, `.Recently Deleted` in the notes folder otherwise).
    func delete(_ id: NoteID) throws
    /// iCloud conflict versions waiting for `id`, oldest first.
    func conflictVersions(for id: NoteID) -> [NoteConflictVersion]
    /// Marks one conflict version resolved after its merge was saved.
    func resolveConflictVersion(for id: NoteID, token: String)
}
