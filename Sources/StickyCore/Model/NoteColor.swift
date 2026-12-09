/// A sticky's colour. Stored by name in the note's frontmatter; the editor page and the app shell
/// map the name to a tint that is mixed into the active DevStyle profile's background.
public enum NoteColor: String, CaseIterable, Sendable, Codable {
    case yellow, blue, green, pink, purple, orange, gray

    public static let `default`: NoteColor = .yellow

    public var displayName: String { rawValue.capitalized }
}
