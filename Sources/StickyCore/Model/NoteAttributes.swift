import Foundation

/// The per-note attributes that sync with the note (decision D7): colour, per-note CSS and the
/// created date. Window frame and collapsed state are per-device layout (`NoteLayout`) and have no
/// field here, so they cannot reach the note file.
public struct NoteAttributes: Equatable, Sendable, Codable {
    /// nil when the note names no colour (the app shows `NoteColor.default`).
    public var color: NoteColor?
    /// Per-note CSS, injected last in the cascade (`@layer user-note`). Empty means none.
    public var css: String
    /// When the note was created, as written in the frontmatter (ISO 8601). nil when absent.
    public var created: Date?

    public init(color: NoteColor? = nil, css: String = "", created: Date? = nil) {
        self.color = color
        self.css = css
        self.created = created
    }

    public var effectiveColor: NoteColor { color ?? .default }

    public static let empty = NoteAttributes()
}
