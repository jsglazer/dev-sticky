import Foundation
import Testing
@testable import StickyCore

@Suite("Frontmatter metadata")
struct NoteDocumentTests {
    let created = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("colour, CSS and created date round-trip")
    func roundTrip() {
        let css = ".cm-content {\n  font-size: 16px;\n}\n\n.cm-sticky-h1 { color: red; }"
        let document = NoteDocument(attributes: NoteAttributes(color: .blue, css: css, created: created), body: "# Title\nbody\n")
        let text = document.serialized()
        let parsed = NoteDocument.parse(text)
        #expect(parsed.attributes == document.attributes)
        #expect(parsed.body == "# Title\nbody\n")
        #expect(parsed.serialized() == text)
    }

    @Test("the written format")
    func format() {
        let document = NoteDocument(attributes: NoteAttributes(color: .green, css: "a { b: c; }", created: created), body: "hi")
        #expect(document.serialized() == "---\ncolor: green\ncreated: 2025-12-06T05:46:40Z\ncss: |\n  a { b: c; }\n---\nhi")
    }

    @Test("a note without frontmatter loads its whole text as the body and is written back unchanged")
    func missing() {
        let text = "Just text\n---\nwith a rule"
        let parsed = NoteDocument.parse(text)
        #expect(parsed.body == text)
        #expect(parsed.attributes == .empty)
        #expect(parsed.hasFrontmatter == false)
        #expect(parsed.serialized() == text)
    }

    @Test("an unclosed frontmatter fence is body text")
    func unclosed() {
        let text = "---\ncolor: blue\nno closing fence"
        let parsed = NoteDocument.parse(text)
        #expect(parsed.body == text)
        #expect(parsed.attributes == .empty)
    }

    @Test("malformed frontmatter is kept verbatim and the body still loads", arguments: [
        "---\nthis is not yaml\n---\nBody line",
        "---\ncolor: chartreuse\n---\nBody line",
        "---\ncreated: yesterday\n---\nBody line",
        "---\n  indented: first\n---\nBody line"
    ])
    func malformed(text: String) {
        let parsed = NoteDocument.parse(text)
        #expect(parsed.body == "Body line")
        #expect(parsed.malformedFrontmatter != nil)
        #expect(parsed.serialized() == text, "unchanged attributes write the malformed block back as-is")
    }

    @Test("changing a malformed note's colour keeps the unreadable lines as comments")
    func malformedThenChanged() {
        var parsed = NoteDocument.parse("---\nthis is not yaml\n---\nBody")
        parsed.attributes.color = .pink
        let text = parsed.serialized()
        #expect(text.contains("color: pink"))
        #expect(text.contains("# this is not yaml"))
        let again = NoteDocument.parse(text)
        #expect(again.attributes.color == .pink)
        #expect(again.body == "Body")
    }

    @Test("unknown keys and comments are preserved")
    func unknownKeys() {
        let text = "---\ncolor: yellow\ntags: [a, b]\n# a comment\nnested:\n  child: 1\n---\nBody"
        let parsed = NoteDocument.parse(text)
        #expect(parsed.attributes.color == .yellow)
        #expect(parsed.extraLines == ["tags: [a, b]", "# a comment", "nested:", "  child: 1"])
        #expect(NoteDocument.parse(parsed.serialized()) == parsed)
    }

    @Test("CRLF files parse")
    func crlf() {
        let parsed = NoteDocument.parse("---\r\ncolor: gray\r\n---\r\nBody")
        #expect(parsed.attributes.color == .gray)
        #expect(parsed.body == "Body")
    }

    @Test("a window frame has no place in the note file")
    func noLayoutInNote() {
        // NoteAttributes is the only thing serialized into frontmatter; it has no frame/collapsed field.
        let labels = Mirror(reflecting: NoteAttributes()).children.compactMap(\.label)
        #expect(Set(labels) == ["color", "css", "created"])
    }

    @Test("title is the first non-empty line without markers", arguments: [
        ("# Groceries\n- milk", "Groceries"),
        ("\n\n  - [ ] call Sam\n", "call Sam"),
        ("", "Untitled"),
        ("> quoted first", "quoted first")
    ])
    func title(body: String, expected: String) {
        #expect(NoteTitle.of(body: body) == expected)
    }
}
