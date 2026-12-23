import Foundation
import Observation
import StickyCore

/// What the session asks of the editor on screen (a WKWebView in the app, a recorder in tests).
/// Every call is fire-and-forget: the session never waits on the editor.
@MainActor
public protocol NoteEditorSink: AnyObject {
    /// Apply a remote change as a minimal edit computed against `baseText` (what Swift believes the
    /// editor holds). The editor refuses it if it holds anything else and calls
    /// `NoteSession.editorRejectedRemote()`.
    func applyRemoteEdit(_ edit: TextEdit, baseText: String)
    /// Replace the whole body (a conflict resolved to the other side).
    func reload(body: String)
    /// The note's colour or CSS changed.
    func attributesChanged(_ attributes: NoteAttributes)
}

/// One open note (decision D5). Swift's session is the source of truth: the editor posts every
/// change here, the session saves within `saveDelay` of a typing pause, and `saveNow()` writes
/// synchronously from this state (quit, background, close) without calling into JavaScript.
///
/// Remote changes (decisions D17 and the builder constraint on remote edits):
/// - No unsaved local edits: applied to the editor as a minimal edit that keeps the selection.
/// - Unsaved local edits: three-way merged against the text last loaded or saved. A clean merge is
///   applied silently and saved; otherwise the session holds a `NoteConflict` for the banner and
///   stops autosaving until it is resolved.
@MainActor
@Observable
public final class NoteSession {
    public let id: NoteID
    /// The note as the user has it now (frontmatter attributes + editor body).
    public private(set) var document: NoteDocument
    /// The file text as last loaded or saved: the base of every merge and the expected content of
    /// every save.
    public private(set) var baseText: String
    public private(set) var isDirty = false
    public private(set) var conflict: NoteConflict?
    /// The last save or merge error, for the shell to show.
    public private(set) var lastError: String?

    public let saveDelay: TimeInterval

    @ObservationIgnored public weak var editor: NoteEditorSink?
    /// Called after the note file was written (the library refreshes its list).
    @ObservationIgnored public var onSaved: ((NoteID) -> Void)?

    @ObservationIgnored private let store: NoteStore
    @ObservationIgnored private let timer: SaveTimer
    /// The remote change last pushed to the editor, kept until the editor accepts or refuses it.
    @ObservationIgnored private var pendingRemote: (previousBase: String, theirsText: String)?

    public init(id: NoteID, fileText: String, store: NoteStore, timer: SaveTimer, saveDelay: TimeInterval = 0.4) {
        self.id = id
        self.store = store
        self.timer = timer
        self.saveDelay = saveDelay
        document = NoteDocument.parse(fileText)
        baseText = fileText
    }

    public var title: String { document.title }
    public var body: String { document.body }
    public var attributes: NoteAttributes { document.attributes }

    // MARK: - Local edits

    /// The editor posted its text.
    public func editorChanged(body: String) {
        guard body != document.body else { return }
        document.body = body
        markDirty()
    }

    public func setColor(_ color: NoteColor) {
        guard document.attributes.color != color else { return }
        document.attributes.color = color
        document.hasFrontmatter = true
        editor?.attributesChanged(document.attributes)
        markDirty()
    }

    public func setNoteCSS(_ css: String) {
        guard document.attributes.css != css else { return }
        document.attributes.css = css
        document.hasFrontmatter = true
        editor?.attributesChanged(document.attributes)
        markDirty()
    }

    private func markDirty() {
        isDirty = document.serialized() != baseText
        guard isDirty, conflict == nil else { return }
        timer.restart(after: saveDelay) { [weak self] in self?.saveNow() }
    }

    // MARK: - Saving

    /// Writes the note now if it has unsaved edits. Synchronous and JavaScript-free, so it is what
    /// quit, background and close call. Returns true when the file holds the session's text after.
    @discardableResult
    public func saveNow() -> Bool {
        timer.cancel()
        guard isDirty else { return true }
        guard conflict == nil else { return false }
        return write()
    }

    /// Like `saveNow`, but also saves while an iCloud conflict version waits for an answer: that
    /// version is kept apart by iCloud, so the note file can still take the local text. The banner
    /// comes back when the note is opened again.
    func saveForClosing() -> Bool {
        if saveNow() { return true }
        guard conflict?.versionToken != nil else { return false }
        return write()
    }

    private func write() -> Bool {
        let text = document.serialized()
        do {
            try store.write(id, text: text, expected: baseText)
            baseText = text
            isDirty = false
            pendingRemote = nil
            lastError = nil
            onSaved?(id)
            return true
        } catch let NoteStoreError.changedOnDisk(_, current) {
            receiveDiskText(current)
            return conflict == nil && isDirty == false
        } catch {
            lastError = String(describing: error)
            return false
        }
    }

    // MARK: - Remote changes

    /// The note file now holds `text` (seen by the folder watcher, or by a refused save).
    public func receiveDiskText(_ text: String) {
        if text == baseText { return } // our own write, or nothing new
        let theirs = NoteDocument.parse(text)
        if theirs == document {
            // already have it (another device made the same change)
            baseText = text
            isDirty = document.serialized() != baseText
            return
        }
        if isDirty == false, conflict == nil {
            pendingRemote = (baseText, text)
            replaceDocument(with: theirs)
            baseText = text
            return
        }
        merge(theirs: theirs, theirsText: text, base: NoteDocument.parse(baseText), versionToken: nil)
    }

    /// The editor refused the last remote edit because it held an unsent keystroke. Its text has
    /// already arrived through `editorChanged`; merge the remote change against it instead.
    public func editorRejectedRemote() {
        guard let pending = pendingRemote else { return }
        pendingRemote = nil
        baseText = pending.previousBase
        isDirty = true
        merge(theirs: NoteDocument.parse(pending.theirsText), theirsText: pending.theirsText, base: NoteDocument.parse(pending.previousBase), versionToken: nil)
    }

    /// An iCloud conflict version of this note. Its common ancestor is unknown, so the merge is
    /// clean only when both sides hold the same note; otherwise the banner asks.
    public func receiveConflictVersion(_ version: NoteConflictVersion) {
        guard conflict == nil else { return }
        let theirs = NoteDocument.parse(version.text)
        if theirs == document {
            store.resolveConflictVersion(for: id, token: version.token)
            return
        }
        merge(theirs: theirs, theirsText: version.text, base: nil, versionToken: version.token)
    }

    private func merge(theirs: NoteDocument, theirsText: String, base: NoteDocument?, versionToken: String?) {
        switch NoteMerge.merge(base: base, mine: document, theirs: theirs) {
        case let .clean(merged):
            replaceDocument(with: merged)
            if versionToken == nil { baseText = theirsText }
            isDirty = document.serialized() != baseText
            if isDirty { saveNow() }
            if let versionToken { store.resolveConflictVersion(for: id, token: versionToken) }
        case let .conflict(_, attributeConflicts):
            timer.cancel()
            conflict = NoteConflict(base: base, mine: document, theirs: theirs, theirsText: theirsText, versionToken: versionToken, attributeConflicts: attributeConflicts)
        }
    }

    /// Pushes `newDocument` into the editor as a minimal edit (selection kept) and adopts it.
    private func replaceDocument(with newDocument: NoteDocument) {
        let old = document
        document = newDocument
        if let edit = TextEdit.minimal(from: old.body, to: newDocument.body) {
            editor?.applyRemoteEdit(edit, baseText: old.body)
        }
        if old.attributes != newDocument.attributes { editor?.attributesChanged(newDocument.attributes) }
    }

    // MARK: - Conflict resolution

    /// Resolves the banner. For `.keepBoth`, returns the other version for the caller to save as a
    /// new note; this note keeps the local version.
    @discardableResult
    public func resolveConflict(_ choice: ConflictChoice) -> NoteDocument? {
        guard let current = conflict else { return nil }
        conflict = nil
        var other: NoteDocument?
        switch choice {
        case .keepMine, .keepBoth:
            if current.versionToken == nil { baseText = current.theirsText }
            isDirty = true
            if choice == .keepBoth { other = current.theirs }
        case .keepTheirs:
            document = current.theirs
            editor?.reload(body: current.theirs.body)
            editor?.attributesChanged(current.theirs.attributes)
            if current.versionToken == nil {
                baseText = current.theirsText
                isDirty = false
            } else {
                isDirty = true
            }
        }
        // the file now has to hold the chosen text; the conflict version (if any) is resolved after
        if isDirty == false || saveNow() {
            if let token = current.versionToken { store.resolveConflictVersion(for: id, token: token) }
        }
        return other
    }
}
