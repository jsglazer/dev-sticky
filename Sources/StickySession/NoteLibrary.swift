import Foundation
import Observation
import StickyCore

/// A note as the lists show it.
public struct NoteSummary: Equatable, Sendable, Identifiable {
    public var id: NoteID
    public var title: String
    public var color: NoteColor
    public var modifiedAt: Date

    public init(id: NoteID, title: String, color: NoteColor, modifiedAt: Date) {
        self.id = id
        self.title = title
        self.color = color
        self.modifiedAt = modifiedAt
    }
}

/// Every note in the folder plus the sessions of the open ones. Foundation-only and tested on a temp
/// folder; the app shell drives it from the folder watcher, the iCloud metadata query, the windows
/// and the app lifecycle.
@MainActor
@Observable
public final class NoteLibrary {
    public private(set) var notes: [NoteSummary] = []
    public private(set) var pending: Set<NoteID> = []
    public private(set) var lastError: String?

    @ObservationIgnored public let store: NoteStore
    @ObservationIgnored private let makeTimer: @MainActor () -> SaveTimer
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeUUID: () -> UUID
    @ObservationIgnored public private(set) var sessions: [NoteID: NoteSession] = [:]

    public init(
        store: NoteStore,
        makeTimer: @escaping @MainActor () -> SaveTimer = { DispatchSaveTimer() },
        now: @escaping () -> Date = Date.init,
        makeUUID: @escaping () -> UUID = UUID.init
    ) {
        self.store = store
        self.makeTimer = makeTimer
        self.now = now
        self.makeUUID = makeUUID
    }

    public func summary(for id: NoteID) -> NoteSummary? { notes.first { $0.id == id } }

    // MARK: - Refresh

    /// Re-reads the folder. Open notes whose file changed get the new text (merged or applied by
    /// their session). Returns the open notes whose files are gone and that had nothing unsaved, so
    /// the shell can close them; a note with unsaved edits is written back instead of lost.
    @discardableResult
    public func refresh() -> [NoteID] {
        let listing: NoteListing
        do {
            listing = try store.list()
        } catch {
            lastError = String(describing: error)
            return []
        }
        lastError = nil
        pending = listing.pending
        var summaries: [NoteSummary] = []
        var present: Set<NoteID> = []
        for file in listing.files {
            present.insert(file.id)
            if let session = sessions[file.id] { session.receiveDiskText(file.text) }
            let document = sessions[file.id]?.document ?? NoteDocument.parse(file.text)
            summaries.append(NoteSummary(id: file.id, title: document.title, color: document.attributes.effectiveColor, modifiedAt: file.modifiedAt))
        }
        notes = summaries
        var removed: [NoteID] = []
        for (id, session) in sessions where present.contains(id) == false && listing.pending.contains(id) == false {
            if session.isDirty {
                session.saveNow() // recreates the file: an unsaved edit outlives a remote delete
            } else {
                sessions[id] = nil
                removed.append(id)
            }
        }
        return removed.sorted()
    }

    /// Looks for iCloud conflict versions of every note and hands the oldest one of each to its
    /// session. Returns the notes that now show a conflict banner.
    @discardableResult
    public func scanConflicts() -> [NoteID] {
        var conflicted: [NoteID] = []
        for summary in notes {
            guard let version = store.conflictVersions(for: summary.id).first, let session = session(for: summary.id) else { continue }
            session.receiveConflictVersion(version)
            if session.conflict != nil { conflicted.append(summary.id) }
        }
        return conflicted
    }

    // MARK: - Sessions

    /// The open session for a note, opening it from disk when needed.
    public func session(for id: NoteID) -> NoteSession? {
        if let session = sessions[id] { return session }
        guard let text = try? store.read(id) else { return nil }
        let session = NoteSession(id: id, fileText: text, store: store, timer: makeTimer())
        session.onSaved = { [weak self] savedID in self?.noteSaved(savedID) }
        sessions[id] = session
        return session
    }

    /// Saves and forgets a session (its sticky closed). The note stays in the folder. Returns false
    /// if the text could not be stored anywhere; the session then stays open and keeps it.
    @discardableResult
    public func close(_ id: NoteID) -> Bool {
        guard secure(id) else { return false }
        sessions[id] = nil
        return true
    }

    /// Stores the text of every open note, because the app is about to end. Returns the notes whose
    /// text could not be stored.
    public func secureAll() -> [NoteID] {
        sessions.keys.sorted().filter { secure($0) == false }
    }

    /// Stores a note's text even while its conflict banner is unanswered: the local version becomes a
    /// new note and this one takes the other version, so both are kept, as with Keep Both.
    private func secure(_ id: NoteID) -> Bool {
        guard let session = sessions[id], session.saveForClosing() == false else { return true }
        guard session.conflict != nil else { return false }
        do {
            try createNote(from: session.document)
        } catch {
            lastError = String(describing: error)
            return false
        }
        session.resolveConflict(.keepTheirs)
        return session.isDirty == false
    }

    /// Writes every open note now, synchronously from Swift state (quit, background).
    @discardableResult
    public func saveAll() -> Bool {
        var allSaved = true
        for id in sessions.keys.sorted() where sessions[id]?.saveNow() == false {
            allSaved = false
        }
        return allSaved
    }

    /// Resolves a note's conflict banner. Keep Both first saves the other version as a new note, whose
    /// id it returns; if that fails, it throws and the banner stays, so no version is lost.
    @discardableResult
    public func resolveConflict(_ id: NoteID, choice: ConflictChoice) throws -> NoteID? {
        guard let session = sessions[id], let conflict = session.conflict else { return nil }
        let other = choice == .keepBoth ? try createNote(from: conflict.theirs) : nil
        session.resolveConflict(choice)
        return other
    }

    // MARK: - Creating and deleting

    /// Creates an empty note with `color` and the current date in its frontmatter.
    @discardableResult
    public func createNote(color: NoteColor = .default, body: String = "") throws -> NoteID {
        let document = NoteDocument(attributes: NoteAttributes(color: color, created: now()), body: body)
        return try createNote(from: document)
    }

    /// Creates a note from a whole document (Keep Both saves the other version this way).
    @discardableResult
    public func createNote(from document: NoteDocument) throws -> NoteID {
        let id = NoteID(uuid: makeUUID())
        var copy = document
        if copy.attributes.created == nil { copy.attributes.created = now() }
        copy.hasFrontmatter = true
        try store.create(id, text: copy.serialized())
        refresh()
        return id
    }

    /// Recoverable delete. The session is dropped without saving.
    public func delete(_ id: NoteID) throws {
        sessions[id] = nil
        try store.delete(id)
        refresh()
    }

    private func noteSaved(_ id: NoteID) {
        guard let session = sessions[id], let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].title = session.title
        notes[index].color = session.attributes.effectiveColor
        notes[index].modifiedAt = now()
    }
}
