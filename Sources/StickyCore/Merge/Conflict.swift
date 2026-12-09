import Foundation

// Adapted from DevNotes Sources/DevNotesCore/Model/Conflict.swift at commit ce64d39
// (https://github.com/jsglazer/DevNotes), decision D12. dev-sticky keeps the version-ordering plan
// for iCloud conflict versions; the record holds whole note files (frontmatter + body) and the
// resolution choices are the sticky banner's Keep Mine / Keep Theirs / Keep Both (D17).

/// One unresolved on-disk conflict version of a note, reduced to what the merge order needs.
public struct ConflictVersionInfo: Equatable, Sendable {
    public var token: String
    public var modifiedAt: Date

    public init(token: String, modifiedAt: Date) {
        self.token = token
        self.modifiedAt = modifiedAt
    }
}

/// The order in which several conflicting versions of one note are merged: oldest first, each onto
/// the result of the previous one, so none is discarded unseen.
public enum ConflictVersionPlan {
    public static func next(of versions: [ConflictVersionInfo]) -> (version: ConflictVersionInfo, remaining: Int)? {
        let ordered = versions.sorted { ($0.modifiedAt, $0.token) < ($1.modifiedAt, $1.token) }
        guard let first = ordered.first else { return nil }
        return (first, ordered.count - 1)
    }

    /// Old versions may be deleted from the version store only once none is left unresolved.
    public static func mayRemoveStoredVersions(unresolvedRemaining: Int) -> Bool {
        unresolvedRemaining == 0
    }
}

/// A conflict on one open note, shown as a banner on its sticky (D17).
public struct NoteConflict: Equatable, Sendable {
    public var base: NoteDocument?
    public var mine: NoteDocument
    public var theirs: NoteDocument
    /// The file text `theirs` came from: what is on disk now, or an iCloud conflict version.
    public var theirsText: String
    /// The iCloud `NSFileVersion` this came from, or nil for a change seen on disk under an edit.
    public var versionToken: String?
    public var attributeConflicts: [String]

    public init(base: NoteDocument?, mine: NoteDocument, theirs: NoteDocument, theirsText: String, versionToken: String? = nil, attributeConflicts: [String] = []) {
        self.base = base
        self.mine = mine
        self.theirs = theirs
        self.theirsText = theirsText
        self.versionToken = versionToken
        self.attributeConflicts = attributeConflicts
    }
}

/// The banner's choices.
public enum ConflictChoice: String, Sendable, CaseIterable {
    case keepMine, keepTheirs, keepBoth
}
