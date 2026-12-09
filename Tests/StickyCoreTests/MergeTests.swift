import Foundation
import Testing
@testable import StickyCore

@Suite("Three-way and two-way merges")
struct MergeTests {
    @Test("edits to different lines merge cleanly")
    func disjoint() {
        let base = "a\nb\nc\nd"
        let mine = "A\nb\nc\nd"
        let theirs = "a\nb\nc\nD"
        #expect(ThreeWayMerge.merge(base: base, mine: mine, theirs: theirs) == .clean("A\nb\nc\nD"))
    }

    @Test("an insertion on one side and an edit on the other merge")
    func insertAndEdit() {
        let base = "one\ntwo\nthree"
        let mine = "one\ntwo\nnew\nthree"
        let theirs = "ONE\ntwo\nthree"
        #expect(ThreeWayMerge.merge(base: base, mine: mine, theirs: theirs) == .clean("ONE\ntwo\nnew\nthree"))
    }

    @Test("the same change on both sides is taken once")
    func sameChange() {
        #expect(ThreeWayMerge.merge(base: "a\nb", mine: "a\nX", theirs: "a\nX") == .clean("a\nX"))
    }

    @Test("one side unchanged takes the other")
    func oneSide() {
        #expect(ThreeWayMerge.merge(base: "a", mine: "a", theirs: "b") == .clean("b"))
        #expect(ThreeWayMerge.merge(base: "a", mine: "b", theirs: "a") == .clean("b"))
    }

    @Test("different edits to the same line conflict")
    func conflict() {
        let outcome = ThreeWayMerge.merge(base: "a\nb\nc", mine: "a\nB1\nc", theirs: "a\nB2\nc")
        #expect(outcome == .conflicted([.stable(["a"]), .conflict(base: ["b"], mine: ["B1"], theirs: ["B2"]), .stable(["c"])]))
    }

    @Test("a deletion on one side and an edit of the same line on the other conflict")
    func deleteVersusEdit() {
        let outcome = ThreeWayMerge.merge(base: "a\nb\nc", mine: "a\nc", theirs: "a\nB\nc")
        guard case .conflicted = outcome else {
            Issue.record("expected a conflict, got \(outcome)")
            return
        }
    }

    @Test("two-way (no base): equal texts are clean, different texts conflict")
    func twoWay() {
        #expect(ThreeWayMerge.merge(base: nil, mine: "x", theirs: "x") == .clean("x"))
        #expect(ThreeWayMerge.merge(base: nil, mine: "x\ny", theirs: "x\nz") == .conflicted([.conflict(base: [], mine: ["x", "y"], theirs: ["x", "z"])]))
    }

    // MARK: - Whole notes (text + synced attributes)

    func note(_ body: String, color: NoteColor? = .yellow, css: String = "") -> NoteDocument {
        NoteDocument(attributes: NoteAttributes(color: color, css: css, created: Date(timeIntervalSince1970: 0)), body: body)
    }

    @Test("a colour change on one device and a text edit on the other merge")
    func attributesAndText() {
        let base = note("a\nb")
        let mine = note("a\nb\nc")
        let theirs = note("a\nb", color: .blue)
        #expect(NoteMerge.merge(base: base, mine: mine, theirs: theirs) == .clean(note("a\nb\nc", color: .blue)))
    }

    @Test("per-note CSS merges line by line")
    func cssMerge() {
        let base = note("x", css: "a {}\n/* keep */\nb {}")
        let mine = note("x", css: "a { color: red; }\n/* keep */\nb {}")
        let theirs = note("x", css: "a {}\n/* keep */\nb { color: blue; }")
        #expect(NoteMerge.merge(base: base, mine: mine, theirs: theirs) == .clean(note("x", css: "a { color: red; }\n/* keep */\nb { color: blue; }")))
    }

    @Test("different colours on both sides conflict")
    func colourConflict() {
        let outcome = NoteMerge.merge(base: note("x"), mine: note("x", color: .pink), theirs: note("x", color: .green))
        #expect(outcome == .conflict(bodyBlocks: nil, attributeConflicts: ["color"]))
    }

    @Test("a body conflict is reported with its blocks")
    func bodyConflict() {
        let outcome = NoteMerge.merge(base: note("a"), mine: note("b"), theirs: note("c"))
        #expect(outcome == .conflict(bodyBlocks: [.conflict(base: ["a"], mine: ["b"], theirs: ["c"])], attributeConflicts: []))
    }

    @Test("two-way note merge with no base")
    func twoWayNote() {
        #expect(NoteMerge.merge(base: nil, mine: note("same"), theirs: note("same")) == .clean(note("same")))
        if case .clean = NoteMerge.merge(base: nil, mine: note("a"), theirs: note("b")) {
            Issue.record("different notes without a base must conflict")
        }
    }
}

@Suite("Minimal text edits")
struct TextEditTests {
    @Test("the edit keeps the common prefix and suffix", arguments: [
        ("hello world", "hello brave world", TextEdit(from: 6, to: 6, insert: "brave ")),
        ("abc", "abd", TextEdit(from: 2, to: 3, insert: "d")),
        ("abc", "", TextEdit(from: 0, to: 3, insert: "")),
        ("", "x", TextEdit(from: 0, to: 0, insert: "x")),
        ("aaa", "aa", TextEdit(from: 2, to: 3, insert: ""))
    ])
    func minimal(old: String, new: String, expected: TextEdit) {
        let edit = TextEdit.minimal(from: old, to: new)
        #expect(edit == expected)
        #expect(edit?.applied(to: old) == new)
    }

    @Test("equal texts need no edit")
    func none() {
        #expect(TextEdit.minimal(from: "same", to: "same") == nil)
    }

    @Test("offsets are UTF-16 and never split a surrogate pair", arguments: [
        ("a😀b", "a😁b"),
        ("😀", "😀x"),
        ("x😀", "😀"),
        ("∑ é 😀 z", "∑ é 😃 z")
    ])
    func utf16(old: String, new: String) throws {
        let edit = try #require(TextEdit.minimal(from: old, to: new))
        #expect(edit.applied(to: old) == new)
        let units = Array(old.utf16)
        if edit.from < units.count { #expect(UTF16.isTrailSurrogate(units[edit.from]) == false) }
        if edit.to < units.count { #expect(UTF16.isTrailSurrogate(units[edit.to]) == false) }
    }

    @Test("out-of-range edits do not apply")
    func outOfRange() {
        #expect(TextEdit(from: 2, to: 9, insert: "").applied(to: "abc") == nil)
    }
}
