import Foundation
import StickyCore
import Testing
@testable import StickySession

@Suite("Note session: saving, remote changes, conflicts")
@MainActor
struct NoteSessionTests {
    let id = NoteID("note.md")
    let original = "---\ncolor: yellow\n---\nline one\nline two\nline three"

    func make() throws -> (TempFolder, FileNoteStore, ManualTimer, NoteSession, RecordingEditor) {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try store.create(id, text: original)
        let timer = ManualTimer()
        let session = NoteSession(id: id, fileText: original, store: store, timer: timer)
        let editor = RecordingEditor(text: session.body)
        editor.session = session
        session.editor = editor
        return (folder, store, timer, session, editor)
    }

    @Test("an edit schedules a save after the typing pause and writes frontmatter + body")
    func autosave() throws {
        let (_, store, timer, session, _) = try make()
        session.editorChanged(body: "line one\nline two!\nline three")
        #expect(session.isDirty)
        #expect(timer.lastDelay == 0.4)
        timer.fire()
        #expect(session.isDirty == false)
        #expect(try store.read(id) == "---\ncolor: yellow\n---\nline one\nline two!\nline three")
    }

    @Test("saveNow writes at once and cancels the pending autosave")
    func saveNow() throws {
        let (_, store, timer, session, _) = try make()
        session.editorChanged(body: "changed")
        #expect(session.saveNow())
        #expect(timer.isPending == false)
        #expect(try store.read(id).hasSuffix("\nchanged"))
    }

    @Test("colour and CSS changes are saved in the frontmatter")
    func attributes() throws {
        let (_, store, timer, session, editor) = try make()
        session.setColor(.blue)
        session.setNoteCSS("a { color: red; }")
        timer.fire()
        let saved = NoteDocument.parse(try store.read(id))
        #expect(saved.attributes.color == .blue)
        #expect(saved.attributes.css == "a { color: red; }")
        #expect(editor.attributeChanges.count == 2)
    }

    @Test("a remote change to a clean note is applied as a minimal edit")
    func remoteClean() throws {
        let (folder, _, _, session, editor) = try make()
        let remote = "---\ncolor: yellow\n---\nline one\nline two (from iPhone)\nline three"
        try folder.write(id.rawValue, remote)
        session.receiveDiskText(remote)
        #expect(editor.edits == [TextEdit(from: 17, to: 17, insert: " (from iPhone)")])
        #expect(editor.text == "line one\nline two (from iPhone)\nline three")
        #expect(session.isDirty == false)
        #expect(session.baseText == remote)
    }

    @Test("a remote change under unsaved edits merges cleanly and saves the merge")
    func remoteMerge() throws {
        let (folder, store, timer, session, editor) = try make()
        editor.type("LINE ONE\nline two\nline three")
        let remote = "---\ncolor: yellow\n---\nline one\nline two\nline three (remote)"
        try folder.write(id.rawValue, remote)
        session.receiveDiskText(remote)
        #expect(session.conflict == nil)
        #expect(editor.text == "LINE ONE\nline two\nline three (remote)")
        #expect(session.isDirty == false, "the merge was saved")
        #expect(try store.read(id).hasSuffix("LINE ONE\nline two\nline three (remote)"))
        #expect(timer.isPending == false)
    }

    @Test("a refused save becomes a merge, never an overwrite")
    func refusedSave() throws {
        let (folder, store, _, session, _) = try make()
        session.editorChanged(body: "line one\nline two\nline three\nmine")
        let remote = "---\ncolor: blue\n---\nline one\nline two\nline three"
        try folder.write(id.rawValue, remote)
        #expect(session.saveNow())
        let saved = NoteDocument.parse(try store.read(id))
        #expect(saved.body == "line one\nline two\nline three\nmine")
        #expect(saved.attributes.color == .blue)
    }

    @Test("conflicting edits raise a conflict and stop autosave; the disk keeps the remote text")
    func conflict() throws {
        let (folder, store, timer, session, _) = try make()
        session.editorChanged(body: "line one\nmine\nline three")
        let remote = "---\ncolor: yellow\n---\nline one\ntheirs\nline three"
        try folder.write(id.rawValue, remote)
        session.receiveDiskText(remote)
        #expect(session.conflict?.theirs.body == "line one\ntheirs\nline three")
        #expect(session.conflict?.mine.body == "line one\nmine\nline three")
        #expect(timer.isPending == false)
        #expect(session.saveNow() == false)
        #expect(try store.read(id) == remote)
    }

    @Test("Keep Mine writes mine over the remote text")
    func keepMine() throws {
        let (folder, store, _, session, _) = try make()
        session.editorChanged(body: "line one\nmine\nline three")
        let remote = "---\ncolor: yellow\n---\nline one\ntheirs\nline three"
        try folder.write(id.rawValue, remote)
        session.receiveDiskText(remote)
        #expect(session.resolveConflict(.keepMine) == nil)
        #expect(session.conflict == nil)
        #expect(NoteDocument.parse(try store.read(id)).body == "line one\nmine\nline three")
    }

    @Test("Keep Theirs reloads the editor and keeps the remote text")
    func keepTheirs() throws {
        let (folder, store, _, session, editor) = try make()
        session.editorChanged(body: "line one\nmine\nline three")
        let remote = "---\ncolor: yellow\n---\nline one\ntheirs\nline three"
        try folder.write(id.rawValue, remote)
        session.receiveDiskText(remote)
        session.resolveConflict(.keepTheirs)
        #expect(editor.reloads == ["line one\ntheirs\nline three"])
        #expect(session.isDirty == false)
        #expect(try store.read(id) == remote)
    }

    @Test("Keep Both keeps mine here and hands back theirs for a new note")
    func keepBoth() throws {
        let (folder, store, _, session, _) = try make()
        session.editorChanged(body: "line one\nmine\nline three")
        let remote = "---\ncolor: yellow\n---\nline one\ntheirs\nline three"
        try folder.write(id.rawValue, remote)
        session.receiveDiskText(remote)
        let other = session.resolveConflict(.keepBoth)
        #expect(other?.body == "line one\ntheirs\nline three")
        #expect(NoteDocument.parse(try store.read(id)).body == "line one\nmine\nline three")
    }

    @Test("an editor holding an unsent keystroke refuses the remote edit, and the two are merged")
    func rejectedRemote() throws {
        let (folder, store, _, session, editor) = try make()
        editor.unsentText = "line one!\nline two\nline three" // typed, not yet posted
        let remote = "---\ncolor: yellow\n---\nline one\nline two\nline three (remote)"
        try folder.write(id.rawValue, remote)
        session.receiveDiskText(remote)
        #expect(session.conflict == nil)
        #expect(session.body == "line one!\nline two\nline three (remote)")
        #expect(NoteDocument.parse(try store.read(id)).body == "line one!\nline two\nline three (remote)")
    }

    @Test("our own write echoed back by the watcher changes nothing")
    func ownEcho() throws {
        let (_, store, timer, session, editor) = try make()
        session.editorChanged(body: "new")
        timer.fire()
        session.receiveDiskText(try store.read(id))
        #expect(editor.edits.isEmpty)
        #expect(session.isDirty == false)
    }
}
