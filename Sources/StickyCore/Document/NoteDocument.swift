import Foundation

/// A note file split into its YAML frontmatter and its Markdown body (decision D7).
///
/// The editor only ever sees `body`; the frontmatter is parsed here and written back on save. The
/// format the app writes:
///
///     ---
///     color: yellow
///     created: 2026-12-09T11:23:00Z
///     css: |
///       .cm-content { font-size: 16px; }
///     ---
///     First line is the title
///
/// Rules:
/// - A file that does not start with a `---` line, or has no closing `---` line, has no
///   frontmatter: the whole file is the body.
/// - Unknown keys and `#` comment lines are kept, in order, after the known keys.
/// - Frontmatter that does not parse (a line that is neither `key: value`, an indented
///   continuation, a comment nor blank, or a bad value) is malformed: its text is kept verbatim,
///   the attributes are empty, and the body still loads. If the attributes are later changed, the
///   malformed lines are kept as `#` comments under the new frontmatter, so nothing is lost.
public struct NoteDocument: Equatable, Sendable {
    public var attributes: NoteAttributes
    public var body: String
    /// Unknown keys (with their continuation lines) and comments, written after the known keys.
    public var extraLines: [String]
    /// The verbatim inner text of frontmatter that did not parse, or nil.
    public var malformedFrontmatter: String?
    /// Whether the file had (or should be written with) a frontmatter block.
    public var hasFrontmatter: Bool
    /// The attributes as parsed, to tell whether a malformed block may be written back verbatim.
    private var loadedAttributes: NoteAttributes

    public init(attributes: NoteAttributes = .empty, body: String, extraLines: [String] = [], hasFrontmatter: Bool = true) {
        self.attributes = attributes
        self.body = body
        self.extraLines = extraLines
        malformedFrontmatter = nil
        self.hasFrontmatter = hasFrontmatter
        loadedAttributes = attributes
    }

    public var title: String { NoteTitle.of(body: body) }

    // MARK: - Parsing

    public static func parse(_ text: String) -> NoteDocument {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var lines = normalized.components(separatedBy: "\n")
        guard lines.first == "---", let close = lines.dropFirst().firstIndex(of: "---") else {
            return NoteDocument(body: text, hasFrontmatter: false)
        }
        let inner = Array(lines[1 ..< close])
        lines.removeSubrange(0 ... close)
        let body = lines.joined(separator: "\n")
        switch FrontmatterParser.parse(inner) {
        case let .success(parsed):
            var document = NoteDocument(attributes: parsed.attributes, body: body, extraLines: parsed.extraLines)
            document.loadedAttributes = parsed.attributes
            return document
        case .failure:
            var document = NoteDocument(body: body)
            document.malformedFrontmatter = inner.joined(separator: "\n")
            return document
        }
    }

    // MARK: - Serializing

    /// The file text to write. Parsing it again gives back an equal document.
    public func serialized() -> String {
        guard hasFrontmatter else { return body }
        if let malformedFrontmatter, attributes == loadedAttributes {
            return "---\n\(malformedFrontmatter)\n---\n\(body)"
        }
        var lines: [String] = []
        if let color = attributes.color { lines.append("color: \(color.rawValue)") }
        if let created = attributes.created { lines.append("created: \(FrontmatterParser.formatDate(created))") }
        if attributes.css.isEmpty == false {
            lines.append("css: |")
            for cssLine in attributes.css.components(separatedBy: "\n") {
                lines.append(cssLine.isEmpty ? "" : "  \(cssLine)")
            }
        }
        lines.append(contentsOf: extraLines)
        if let malformedFrontmatter {
            lines.append("# kept from frontmatter that could not be read:")
            lines.append(contentsOf: malformedFrontmatter.components(separatedBy: "\n").map { "# \($0)" })
        }
        return (["---"] + lines + ["---"]).joined(separator: "\n") + "\n" + body
    }

    /// Equal content ignoring how it was loaded.
    public static func == (lhs: NoteDocument, rhs: NoteDocument) -> Bool {
        lhs.attributes == rhs.attributes && lhs.body == rhs.body && lhs.extraLines == rhs.extraLines
            && lhs.malformedFrontmatter == rhs.malformedFrontmatter && lhs.hasFrontmatter == rhs.hasFrontmatter
    }
}

/// The minimal YAML subset the frontmatter uses: `key: value` scalars, `key: |` block scalars with
/// two-space-indented lines, `#` comments and blank lines. Pure.
enum FrontmatterParser {
    struct Parsed: Equatable {
        var attributes: NoteAttributes
        var extraLines: [String]
    }

    struct Malformed: Error, Equatable {
        var line: Int
    }

    static func parse(_ lines: [String]) -> Result<Parsed, Malformed> {
        var attributes = NoteAttributes()
        var extra: [String] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty || line.hasPrefix("#") {
                extra.append(line)
                index += 1
                continue
            }
            guard line.first?.isWhitespace == false, let colon = line.firstIndex(of: ":") else {
                return .failure(Malformed(line: index))
            }
            let key = String(line[..<colon])
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard key.isEmpty == false, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
                return .failure(Malformed(line: index))
            }
            // continuation lines: indented (or blank lines followed by more indented lines)
            var block: [String] = []
            var next = index + 1
            while next < lines.count {
                let candidate = lines[next]
                if candidate.hasPrefix(" ") || candidate.hasPrefix("\t") {
                    block.append(candidate)
                    next += 1
                } else if candidate.isEmpty, lines[(next + 1)...].first(where: { $0.isEmpty == false })?.hasPrefix(" ") == true {
                    block.append(candidate)
                    next += 1
                } else {
                    break
                }
            }
            switch key {
            case "color":
                guard block.isEmpty, let color = NoteColor(rawValue: unquote(value).lowercased()) else {
                    return .failure(Malformed(line: index))
                }
                attributes.color = color
            case "created":
                guard block.isEmpty, let date = parseDate(unquote(value)) else { return .failure(Malformed(line: index)) }
                attributes.created = date
            case "css":
                if value == "|" || value == "|-" || value == "|+" {
                    attributes.css = block.map { $0.hasPrefix("  ") ? String($0.dropFirst(2)) : $0.trimmingCharacters(in: .whitespaces) }
                        .joined(separator: "\n")
                } else if block.isEmpty {
                    attributes.css = unquote(value)
                } else {
                    return .failure(Malformed(line: index))
                }
            default:
                extra.append(line)
                extra.append(contentsOf: block)
            }
            index = next
        }
        return .success(Parsed(attributes: attributes, extraLines: extra))
    }

    static func unquote(_ value: String) -> String {
        guard value.count >= 2 else { return value }
        if (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
            return String(value.dropFirst().dropLast())
        }
        return value
    }

    static func parseDate(_ text: String) -> Date? {
        let full = ISO8601DateFormatter()
        full.formatOptions = [.withInternetDateTime]
        if let date = full.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    static func formatDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
