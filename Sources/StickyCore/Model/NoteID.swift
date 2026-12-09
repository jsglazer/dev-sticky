import Foundation

/// A note's identity: its file name in the notes folder, `<UUID>.md` for notes the app creates (D6).
public struct NoteID: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    /// A fresh `<UUID>.md` id. The UUID is passed in, so core logic never generates randomness itself.
    public init(uuid: UUID) {
        rawValue = "\(uuid.uuidString).md"
    }

    public var description: String { rawValue }

    public static func < (lhs: NoteID, rhs: NoteID) -> Bool { lhs.rawValue < rhs.rawValue }
}
