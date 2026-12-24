/// A sticky's colour. Stored by name in the note's frontmatter; the app shows it
/// as a dot beside the note's title. The note's background is the DevStyle profile's.
public enum NoteColor: String, CaseIterable, Sendable, Codable {
    case yellow, blue, green, pink, purple, orange, gray

    public static let `default`: NoteColor = .yellow

    public var displayName: String { rawValue.capitalized }
}
