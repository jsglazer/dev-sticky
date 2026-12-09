/// One replacement in UTF-16 offsets, the unit CodeMirror positions use. Pure.
public struct TextEdit: Equatable, Sendable, Codable {
    public var from: Int
    public var to: Int
    public var insert: String

    public init(from: Int, to: Int, insert: String) {
        self.from = from
        self.to = to
        self.insert = insert
    }

    /// The smallest single replacement that turns `old` into `new` (common prefix and suffix kept),
    /// so a remote change applied in the editor leaves the caret and selection where they were.
    /// nil when the texts are equal. Never splits a surrogate pair.
    public static func minimal(from old: String, to new: String) -> TextEdit? {
        let a = Array(old.utf16)
        let b = Array(new.utf16)
        if a == b { return nil }
        var prefix = 0
        let limit = min(a.count, b.count)
        while prefix < limit, a[prefix] == b[prefix] { prefix += 1 }
        if prefix > 0, prefix < a.count || prefix < b.count, UTF16.isLeadSurrogate(a[prefix - 1]) { prefix -= 1 }
        var suffix = 0
        while suffix < limit - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
        if suffix > 0 {
            let firstKept = a.count - suffix
            if firstKept < a.count, UTF16.isTrailSurrogate(a[firstKept]) { suffix -= 1 }
        }
        let insertUnits = b[prefix ..< (b.count - suffix)]
        return TextEdit(from: prefix, to: a.count - suffix, insert: String(decoding: insertUnits, as: UTF16.self))
    }

    /// Applies the edit to `text` (UTF-16 offsets). Returns nil when the offsets are out of range.
    public func applied(to text: String) -> String? {
        let units = Array(text.utf16)
        guard from >= 0, from <= to, to <= units.count else { return nil }
        let result = Array(units[..<from]) + Array(insert.utf16) + Array(units[to...])
        return String(decoding: result, as: UTF16.self)
    }
}
