import Foundation

/// A note's title is its first non-empty line (decision D6), with heading markers, list markers and
/// surrounding whitespace removed. Pure.
public enum NoteTitle {
    public static let untitled = "Untitled"

    public static func of(body: String, maxLength: Int = 80) -> String {
        for rawLine in body.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            while line.hasPrefix("#") { line.removeFirst() }
            for marker in ["- [ ] ", "- [x] ", "- [X] ", "- ", "* ", "+ ", "> "] where line.hasPrefix(marker) {
                line.removeFirst(marker.count)
                break
            }
            line = line.trimmingCharacters(in: .whitespaces)
            guard line.isEmpty == false else { continue }
            return line.count > maxLength ? String(line.prefix(maxLength)) + "…" : line
        }
        return untitled
    }
}
