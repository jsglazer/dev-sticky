/// The style sheets injected into a sticky's editor page, in cascade order (decision D10):
///
///     @layer app-base, ds-profile, app-override, user-global, user-note;
///
/// `app-base` is the page's own stylesheet; this builds the rest. Each sheet becomes its own
/// `<style>` element, so one that fails to parse cannot stop another, and user sheets are sanitized
/// and wrapped in their layer so per-note CSS always wins over global CSS. Pure.
public struct StyleSheet: Equatable, Sendable, Codable {
    public var id: String
    public var css: String

    public init(id: String, css: String) {
        self.id = id
        self.css = css
    }
}

public enum StyleCascade {
    public static let layerOrder = ["app-base", "ds-profile", "app-override", "user-global", "user-note"]
    public static let layerOrderCSS = "@layer \(layerOrder.joined(separator: ", "));"

    /// - Parameters:
    ///   - profileCSS: the active DevStyle profile's CSS (trusted: built in or the user's DevStyle folder).
    ///   - globalCSS: the user's global CSS (sanitized).
    ///   - noteCSS: this note's CSS from its frontmatter (sanitized).
    public static func sheets(profileCSS: String, globalCSS: String, noteCSS: String) -> [StyleSheet] {
        [
            StyleSheet(id: "ds-profile", css: wrap(profileCSS, layer: "ds-profile")),
            StyleSheet(id: "user-global", css: wrap(CSSSanitizer.sanitize(globalCSS).css, layer: "user-global")),
            StyleSheet(id: "user-note", css: wrap(CSSSanitizer.sanitize(noteCSS).css, layer: "user-note"))
        ]
    }

    static func wrap(_ css: String, layer: String) -> String {
        css.isEmpty ? "" : "@layer \(layer) {\n\(css)\n}"
    }
}
