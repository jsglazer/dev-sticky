import Testing
@testable import StickyCore

@Suite("User CSS sanitizer")
struct CSSSanitizerTests {
    @Test("remote url() is neutralized", arguments: [
        "body { background: url(http://evil.example/p.gif); }",
        "body { background: url('https://evil.example/p.gif'); }",
        "body { background: URL( \"//evil.example/p.gif\" ); }",
        "@font-face { font-family: x; src: url(https://evil.example/f.woff2); }"
    ])
    func remoteURL(css: String) {
        let result = CSSSanitizer.sanitize(css)
        #expect(result.css.contains("evil.example") == false)
        #expect(result.css.contains("url(\"data:,\")"))
        #expect(result.notes.isEmpty == false)
    }

    @Test("@import is removed")
    func importRule() {
        let result = CSSSanitizer.sanitize("@import url(https://evil.example/a.css);\n@IMPORT 'https://evil.example/b.css';\nb { color: red; }")
        #expect(result.css.contains("evil.example") == false)
        #expect(result.css.contains("b { color: red; }"))
    }

    @Test("comments cannot hide an import")
    func commentHiding() {
        let result = CSSSanitizer.sanitize("@im/**/port url(https://evil.example/a.css);")
        #expect(result.css.contains("evil.example") == false)
    }

    @Test("image-set string sources are neutralized")
    func imageSet() {
        let result = CSSSanitizer.sanitize("a { background: image-set(\"https://evil.example/a.png\" 1x); }")
        #expect(result.css.contains("evil.example") == false)
    }

    @Test("data: URLs are kept")
    func dataURL() {
        let css = "a { background: url(data:image/png;base64,AAAA); }"
        #expect(CSSSanitizer.sanitize(css).css == css)
    }

    @Test("a stray } cannot close the layer early, and a missing } is added")
    func braces() {
        #expect(CSSSanitizer.sanitize("a { color: red; } } b { color: blue; }").css == "a { color: red; }  b { color: blue; }")
        #expect(CSSSanitizer.sanitize("a { color: red;").css == "a { color: red;}")
        #expect(CSSSanitizer.sanitize("a::after { content: \"}\"; }").css == "a::after { content: \"}\"; }")
    }

    @Test("ordinary CSS passes unchanged")
    func passThrough() {
        let css = ".cm-content { font-size: 16px; }\n:root { --sticky-tint: #ffcc00; }"
        let result = CSSSanitizer.sanitize(css)
        #expect(result.css == css)
        #expect(result.notes.isEmpty)
    }
}

@Suite("Style cascade")
struct StyleCascadeTests {
    @Test("sheets come in layer order with per-note CSS last, each in its own sheet")
    func order() {
        let sheets = StyleCascade.sheets(profileCSS: ":root { --ds-bg: #fff; }", globalCSS: "a { color: red; }", noteCSS: "a { color: blue; }")
        #expect(sheets.map(\.id) == ["ds-profile", "user-global", "user-note"])
        #expect(sheets[0].css.hasPrefix("@layer ds-profile {"))
        #expect(sheets[1].css.hasPrefix("@layer user-global {"))
        #expect(sheets[2].css.hasPrefix("@layer user-note {"))
        #expect(StyleCascade.layerOrderCSS == "@layer app-base, ds-profile, app-override, user-global, user-note;")
    }

    @Test("a broken user sheet stays inside its own layer and cannot affect the other")
    func broken() {
        let sheets = StyleCascade.sheets(profileCSS: "", globalCSS: "a { color: red; }}} b {", noteCSS: "c { color: blue; }")
        let global = sheets[1].css
        #expect(global.filter { $0 == "{" }.count == global.filter { $0 == "}" }.count)
        #expect(sheets[2].css == "@layer user-note {\nc { color: blue; }\n}")
    }

    @Test("user sheets are sanitized")
    func sanitized() {
        let sheets = StyleCascade.sheets(profileCSS: "", globalCSS: "@import 'https://x.example/a.css';", noteCSS: "a { background: url(https://x.example/i.png); }")
        #expect(sheets.allSatisfy { $0.css.contains("x.example") == false })
    }

    @Test("empty sheets stay empty (their <style> is cleared)")
    func empty() {
        #expect(StyleCascade.sheets(profileCSS: "", globalCSS: "", noteCSS: "").allSatisfy { $0.css.isEmpty })
    }
}
