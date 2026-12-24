import Foundation
import StickyCore
import Testing
@testable import StickySession

@Suite("Note library")
@MainActor
struct LibraryTests {
    func make() -> (TempFolder, NoteLibrary) {
        let folder = TempFolder()
        let uuids = UUIDSequence()
        let library = NoteLibrary(
            store: FileNoteStore(directory: folder.url),
            makeTimer: { ManualTimer() },
            now: { Date(timeIntervalSince1970: 1_765_000_000) },
            makeUUID: { uuids.make() }
        )
        return (folder, library)
    }

    @Test("a new note gets a UUID file name, its colour and created date")
    func create() throws {
        let (folder, library) = make()
        let id = try library.createNote(color: .green)
        #expect(id.rawValue == "00000000-0000-0000-0000-000000000001.md")
        #expect(try folder.read(id.rawValue) == "---\ncolor: green\ncreated: 2025-12-06T05:46:40Z\n---\n")
        #expect(library.notes.map(\.id) == [id])
        #expect(library.notes.first?.color == .green)
    }

    @Test("the list title follows the first line after a save")
    func titleAfterSave() throws {
        let (_, library) = make()
        let id = try library.createNote()
        let session = try #require(library.session(for: id))
        session.editorChanged(body: "# Shopping\n- milk")
        session.saveNow()
        #expect(library.summary(for: id)?.title == "Shopping")
    }

    @Test("saveAll writes every open note synchronously")
    func saveAll() throws {
        let (folder, library) = make()
        let a = try library.createNote()
        let b = try library.createNote()
        library.session(for: a)?.editorChanged(body: "A")
        library.session(for: b)?.editorChanged(body: "B")
        #expect(library.saveAll())
        #expect(try folder.read(a.rawValue).hasSuffix("\nA"))
        #expect(try folder.read(b.rawValue).hasSuffix("\nB"))
    }

    /// A note with unsaved text whose file was changed by another device in the same place.
    private func makeConflict() throws -> (TempFolder, NoteLibrary, NoteID) {
        let (folder, library) = make()
        let id = try library.createNote(body: "one")
        let session = try #require(library.session(for: id))
        let original = try folder.read(id.rawValue)
        session.editorChanged(body: "mine")
        try folder.write(id.rawValue, original.replacingOccurrences(of: "one", with: "theirs"))
        library.refresh()
        #expect(session.conflict != nil)
        return (folder, library, id)
    }

    private func bodies(_ folder: TempFolder) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.url.path)
            .filter { $0.hasSuffix(".md") }.map { NoteDocument.parse(try folder.read($0)).body }.sorted()
    }

    @Test("closing during a conflict keeps both versions")
    func closeDuringConflict() throws {
        let (folder, library, id) = try makeConflict()
        #expect(library.close(id))
        #expect(library.sessions[id] == nil)
        #expect(try bodies(folder) == ["mine", "theirs"])
        #expect(library.session(for: id)?.body == "theirs")
    }

    @Test("ending the app during a conflict keeps both versions, once")
    func secureDuringConflict() throws {
        let (folder, library, _) = try makeConflict()
        #expect(library.saveAll() == false)
        #expect(library.secureAll().isEmpty)
        #expect(library.secureAll().isEmpty)
        #expect(try bodies(folder) == ["mine", "theirs"])
    }

    @Test("closing during an iCloud conflict saves the local text and leaves the other version waiting")
    func closeDuringCloudConflict() throws {
        let (folder, library) = make()
        let id = try library.createNote(body: "one")
        let session = try #require(library.session(for: id))
        session.receiveConflictVersion(NoteConflictVersion(token: "v1", text: "theirs", modifiedAt: .now, deviceName: "iPad"))
        session.editorChanged(body: "mine")
        #expect(session.saveNow() == false)
        #expect(library.close(id))
        #expect(try bodies(folder) == ["mine"])
    }

    @Test("text that cannot be stored stays in its session")
    func closeWithoutDisk() throws {
        let (folder, library, id) = try makeConflict()
        let plain = try library.createNote(body: "two")
        library.session(for: plain)?.editorChanged(body: "two, edited")
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.url.path)
        defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.url.path) }
        #expect(library.close(id) == false)
        #expect(library.session(for: id)?.body == "mine")
        #expect(library.secureAll() == [id, plain].sorted())
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.url.path)
        #expect(library.secureAll().isEmpty)
        #expect(try bodies(folder) == ["mine", "theirs", "two, edited"])
    }

    @Test("refresh hands changed files to open sessions")
    func refreshUpdatesSessions() throws {
        let (folder, library) = make()
        let id = try library.createNote()
        let session = try #require(library.session(for: id))
        let remote = "---\ncolor: pink\n---\nfrom iPad"
        try folder.write(id.rawValue, remote)
        library.refresh()
        #expect(session.body == "from iPad")
        #expect(library.summary(for: id)?.color == .pink)
    }

    @Test("a remotely deleted clean note is reported for closing; a dirty one is written back")
    func remoteDelete() throws {
        let (folder, library) = make()
        let clean = try library.createNote()
        let dirty = try library.createNote()
        _ = library.session(for: clean)
        library.session(for: dirty)?.editorChanged(body: "unsaved")
        try FileManager.default.removeItem(at: folder.url.appendingPathComponent(clean.rawValue))
        try FileManager.default.removeItem(at: folder.url.appendingPathComponent(dirty.rawValue))
        #expect(library.refresh() == [clean])
        #expect(try folder.read(dirty.rawValue).hasSuffix("\nunsaved"))
    }

    @Test("Keep Both creates a new note from the other version")
    func keepBothCreates() throws {
        let (_, library) = make()
        let other = NoteDocument(attributes: NoteAttributes(color: .blue), body: "theirs")
        let id = try library.createNote(from: other)
        let created = try #require(library.session(for: id))
        #expect(created.body == "theirs")
        #expect(created.attributes.color == .blue)
        #expect(created.attributes.created != nil)
    }

    @Test("Keep Both saves the other version as a new note and keeps mine here")
    func keepBothResolves() throws {
        let (folder, library, id) = try makeConflict()
        let other = try #require(try library.resolveConflict(id, choice: .keepBoth))
        #expect(library.sessions[id]?.conflict == nil)
        #expect(NoteDocument.parse(try folder.read(id.rawValue)).body == "mine")
        #expect(NoteDocument.parse(try folder.read(other.rawValue)).body == "theirs")
    }

    @Test("Keep Both leaves the conflict open when the new note cannot be made")
    func keepBothFails() throws {
        let (folder, library, id) = try makeConflict()
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.url.path) }
        #expect(throws: (any Error).self) { try library.resolveConflict(id, choice: .keepBoth) }
        #expect(library.sessions[id]?.conflict?.theirs.body == "theirs")
        #expect(library.sessions[id]?.body == "mine")
    }

    @Test("delete removes the note recoverably and drops its session")
    func delete() throws {
        let (_, library) = make()
        let id = try library.createNote()
        _ = library.session(for: id)
        try library.delete(id)
        #expect(library.notes.isEmpty)
        #expect(library.sessions[id] == nil)
    }
}

@Suite("Layout store")
@MainActor
struct LayoutStoreTests {
    @Test("layout persists to its own file, apart from the notes")
    func persists() throws {
        let folder = TempFolder()
        let url = folder.url.appendingPathComponent("Support/layout.json")
        let id = NoteID("a.md")
        let store = LayoutStore(fileURL: url)
        store.update(id) {
            $0.frame = Rect(x: 10, y: 20, width: 300, height: 200)
            $0.isCollapsed = true
            $0.floatsOnTop = true
        }
        let reopened = LayoutStore(fileURL: url)
        #expect(reopened.layout(for: id)?.frame == Rect(x: 10, y: 20, width: 300, height: 200))
        #expect(reopened.layout(for: id)?.isCollapsed == true)
        reopened.prune(keeping: [])
        #expect(LayoutStore(fileURL: url).layout(for: id) == nil)
    }

    @Test("a corrupt layout file starts empty")
    func corrupt() throws {
        let folder = TempFolder()
        try folder.write("layout.json", "{not json")
        #expect(LayoutStore(fileURL: folder.url.appendingPathComponent("layout.json")).state == LayoutState())
    }
}

@Suite("Style sync (injected key-value store and folder)")
struct StyleSyncTests {
    @Test("profile choice and follow setting round-trip through the key-value store")
    func choice() {
        let folder = TempFolder()
        let keyValues = MemoryKeyValues()
        let sync = StyleSync(keyValues: keyValues, stylesDirectory: folder.url.appendingPathComponent("Styles"))
        #expect(sync.followShared)
        sync.followShared = false
        sync.lightProfileID = "solarized-light"
        sync.darkProfileID = "../../etc/passwd"
        #expect(keyValues.values[StyleSync.Key.followShared] == "0")
        #expect(sync.lightProfileID == "solarized-light")
        #expect(sync.darkProfileID == nil, "an invalid id is never stored")
    }

    @Test("global CSS and custom profile copies live in the synced Styles folder")
    func files() throws {
        let folder = TempFolder()
        let styles = folder.url.appendingPathComponent("Styles")
        let sync = StyleSync(keyValues: MemoryKeyValues(), stylesDirectory: styles)
        #expect(sync.readGlobalCSS() == "")
        try sync.writeGlobalCSS("a { color: red; }")
        try sync.publishProfileCSS(":root { --ds-bg: #000; }", id: "my-dark")
        let other = StyleSync(keyValues: MemoryKeyValues(), stylesDirectory: styles)
        #expect(other.readGlobalCSS() == "a { color: red; }")
        #expect(other.readProfileCSS("my-dark") == ":root { --ds-bg: #000; }")
        #expect(other.readProfileCSS("missing") == nil)
        #expect(sync.profileCSSURL("Bad/Id") == nil)
    }
}
