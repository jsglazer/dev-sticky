import Foundation
import StickyCore
import Testing
@testable import StickySession

@Suite("File store on a temp folder")
struct FileNoteStoreTests {
    let id = NoteID("00000000-0000-0000-0000-000000000001.md")

    @Test("create, save and reload")
    func createSaveReload() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try store.create(id, text: "first")
        #expect(try store.read(id) == "first")
        try store.write(id, text: "second", expected: "first")
        #expect(try store.read(id) == "second")
        let reopened = FileNoteStore(directory: folder.url)
        #expect(try reopened.read(id) == "second")
        #expect(try reopened.list().files.map(\.id) == [id])
    }

    @Test("a second listing sees a change of the same length, a new file and a deleted one")
    func listsAgain() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try folder.write("a.md", "one")
        try folder.write("b.md", "bbb")
        _ = try store.list()
        try folder.write("a.md", "two")
        try folder.write("c.md", "ccc")
        try FileManager.default.removeItem(at: folder.url.appendingPathComponent("b.md"))
        let texts = try Dictionary(uniqueKeysWithValues: store.list().files.map { ($0.id.rawValue, $0.text) })
        #expect(texts == ["a.md": "two", "c.md": "ccc"])
    }

    @Test("creating over an existing note fails")
    func createExisting() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try store.create(id, text: "a")
        #expect(throws: NoteStoreError.alreadyExists(id)) { try store.create(id, text: "b") }
        #expect(try store.read(id) == "a")
    }

    @Test("a save is refused when the file changed after loading, and nothing is written")
    func changedOnDisk() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try store.create(id, text: "loaded")
        try folder.write(id.rawValue, "changed by another device")
        #expect(throws: NoteStoreError.changedOnDisk(id, current: "changed by another device")) {
            try store.write(id, text: "my edit", expected: "loaded")
        }
        #expect(try store.read(id) == "changed by another device")
    }

    @Test("a save after a remote delete writes the note back")
    func writeAfterDelete() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try store.create(id, text: "loaded")
        try FileManager.default.removeItem(at: folder.url.appendingPathComponent(id.rawValue))
        try store.write(id, text: "my edit", expected: "loaded")
        #expect(try store.read(id) == "my edit")
    }

    @Test("delete is recoverable: the file moves to .Recently Deleted")
    func recoverableDelete() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url, useSystemTrash: false)
        try store.create(id, text: "keep me")
        try store.delete(id)
        #expect(throws: NoteStoreError.notFound(id)) { try store.read(id) }
        #expect(try store.list().files.isEmpty)
        let recovered = try FileManager.default.contentsOfDirectory(at: store.recoverableDirectory, includingPropertiesForKeys: nil)
        #expect(recovered.count == 1)
        #expect(try String(contentsOf: recovered[0], encoding: .utf8) == "keep me")
        #expect(recovered[0].lastPathComponent.hasPrefix("00000000-0000-0000-0000-000000000001 (deleted "))
    }

    @Test("old recoverable copies are purged, recent ones kept")
    func purge() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try FileManager.default.createDirectory(at: store.recoverableDirectory, withIntermediateDirectories: true)
        let old = store.recoverableDirectory.appendingPathComponent("a (deleted 1000).md")
        let recent = store.recoverableDirectory.appendingPathComponent("b (deleted 2000000000).md")
        try Data().write(to: old)
        try Data().write(to: recent)
        store.purgeRecoverable(olderThan: Date(timeIntervalSince1970: 1_500_000_000))
        #expect(FileManager.default.fileExists(atPath: old.path) == false)
        #expect(FileManager.default.fileExists(atPath: recent.path))
    }

    @Test("listing skips hidden files and non-Markdown, and reports iCloud placeholders as pending")
    func listing() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try folder.write("a.md", "A")
        try folder.write("notes.txt", "x")
        try folder.write(".hidden.md", "x")
        try folder.write(".b.md.icloud", "")
        let listing = try store.list()
        #expect(listing.files.map(\.id) == [NoteID("a.md")])
        #expect(listing.pending == [NoteID("b.md")])
    }

    @Test("an id cannot escape the folder")
    func pathEscape() throws {
        let folder = TempFolder()
        let store = FileNoteStore(directory: folder.url)
        try store.create(NoteID("../escape.md"), text: "x")
        #expect(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("escape.md").path))
        #expect(FileManager.default.fileExists(atPath: folder.url.deletingLastPathComponent().appendingPathComponent("escape.md").path) == false)
    }
}
