import Foundation

/// Neutralizes the fetch routes in user CSS (global and per-note) before it is injected into the
/// editor page (decision D11). This is defence in depth: the page's CSP (`default-src 'none'`,
/// fonts and images from the bundle or `data:` only) and the WKContentRuleList block every remote
/// load even if something slipped through here. Pure.
///
/// - `@import …;` rules are commented out.
/// - `url(…)` with anything but a `data:` URL becomes `url("data:,")`.
/// - `image-set(…)` with string sources becomes `none`-safe by passing each string through `url()` rules.
/// - Braces are balanced so a stray `}` cannot close the cascade layer the sheet is wrapped in
///   (which would let the rest of the sheet escape the layer order), and a missing `}` is added.
public enum CSSSanitizer {
    public struct Result: Equatable, Sendable {
        public var css: String
        /// What was changed, for the style settings to show.
        public var notes: [String]
    }

    public static func sanitize(_ css: String) -> Result {
        var notes: [String] = []
        var text = stripComments(css)
        text = neutralizeImports(text, notes: &notes)
        text = neutralizeURLs(text, notes: &notes)
        text = neutralizeImageSet(text, notes: &notes)
        text = balanceBraces(text, notes: &notes)
        return Result(css: text, notes: notes)
    }

    /// Removes `/* … */` comments (they can hide tokens from the passes below).
    static func stripComments(_ css: String) -> String {
        var out = ""
        var index = css.startIndex
        while index < css.endIndex {
            if css[index...].hasPrefix("/*") {
                if let end = css[css.index(index, offsetBy: 2)...].range(of: "*/") {
                    index = end.upperBound
                } else {
                    index = css.endIndex
                }
                out.append(" ")
                continue
            }
            out.append(css[index])
            index = css.index(after: index)
        }
        return out
    }

    static func neutralizeImports(_ css: String, notes: inout [String]) -> String {
        var out = ""
        var rest = Substring(css)
        while let range = rest.range(of: "@import", options: .caseInsensitive) {
            out += rest[..<range.lowerBound]
            let tail = rest[range.lowerBound...]
            let end = tail.firstIndex(of: ";").map { tail.index(after: $0) } ?? tail.endIndex
            out += "/* @import removed */"
            rest = tail[end...]
            notes.append("@import removed")
        }
        out += rest
        return out
    }

    static func neutralizeURLs(_ css: String, notes: inout [String]) -> String {
        var out = ""
        var rest = Substring(css)
        while let range = rest.range(of: "url(", options: .caseInsensitive) {
            out += rest[..<range.lowerBound]
            let inner = rest[range.upperBound...]
            let close = inner.firstIndex(of: ")") ?? inner.endIndex
            let target = inner[..<close].trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                .trimmingCharacters(in: .whitespaces)
            if target.lowercased().hasPrefix("data:") {
                out += rest[range.lowerBound ..< (close < inner.endIndex ? inner.index(after: close) : close)]
            } else {
                out += "url(\"data:,\")"
                notes.append("url(\(target)) blocked")
            }
            rest = close < inner.endIndex ? inner[inner.index(after: close)...] : inner[inner.endIndex...]
        }
        out += rest
        return out
    }

    /// `image-set("https://…" 1x)` loads without `url()`; replace its string sources.
    static func neutralizeImageSet(_ css: String, notes: inout [String]) -> String {
        guard css.range(of: "image-set(", options: .caseInsensitive) != nil else { return css }
        var out = ""
        var rest = Substring(css)
        while let range = rest.range(of: "image-set(", options: .caseInsensitive) {
            out += rest[..<range.upperBound]
            let inner = rest[range.upperBound...]
            let close = inner.firstIndex(of: ")") ?? inner.endIndex
            var args = String(inner[..<close])
            for quote in ["\"", "'"] {
                let parts = args.components(separatedBy: quote)
                guard parts.count >= 3 else { continue }
                args = parts.enumerated().map { index, part in
                    index % 2 == 1 && part.lowercased().hasPrefix("data:") == false ? "data:," : part
                }.joined(separator: quote)
            }
            if args != String(inner[..<close]) { notes.append("image-set source blocked") }
            out += args
            rest = inner[close...]
        }
        out += rest
        return out
    }

    static func balanceBraces(_ css: String, notes: inout [String]) -> String {
        var out = ""
        var depth = 0
        var quote: Character?
        var escaped = false
        for char in css {
            if let open = quote {
                out.append(char)
                if escaped {
                    escaped = false
                } else if char == "\\" {
                    escaped = true
                } else if char == open || char == "\n" {
                    quote = nil
                }
                continue
            }
            switch char {
            case "\"", "'":
                quote = char
                out.append(char)
            case "{":
                depth += 1
                out.append(char)
            case "}":
                if depth == 0 {
                    notes.append("unmatched } removed")
                } else {
                    depth -= 1
                    out.append(char)
                }
            default:
                out.append(char)
            }
        }
        if depth > 0 {
            out += String(repeating: "}", count: depth)
            notes.append("missing } added")
        }
        return out
    }
}
