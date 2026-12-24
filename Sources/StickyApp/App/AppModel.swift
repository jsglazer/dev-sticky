import DevStyleKit
import Foundation
import Observation
import StickyCore
import StickySession

/// The app's composition root and shared state for macOS and iOS: the note library, the editors of
/// open notes, the global style and the iCloud watchers. Window handling is per platform
/// (`StickyWindowManager` on macOS, `IOSRootView` on iOS).
@MainActor
@Observable
final class AppModel {
    static let containerIdentifier = "iCloud.com.jsglazer.devsticky"

    let library: NoteLibrary
    let style: StyleController
    let isUsingICloud: Bool
    private(set) var isReady = false
    /// Notes whose sticky shows a conflict banner (the iOS list marks them).
    private(set) var conflicted: Set<NoteID> = []
    var errorMessage: String?

    @ObservationIgnored let environment = EditorEnvironment()
    @ObservationIgnored private var editors: [NoteID: EditorController] = [:]
    @ObservationIgnored private var watchers: [DirectoryWatcher] = []
    @ObservationIgnored private var downloadMonitor: UbiquityDownloadMonitor?
    @ObservationIgnored private var keyValueObserver: NSObjectProtocol?
    @ObservationIgnored private let notesDirectory: URL
    @ObservationIgnored private let stylesDirectory: URL

    /// Notes whose files disappeared (deleted on another device) and had nothing unsaved.
    @ObservationIgnored var onNotesRemoved: (([NoteID]) -> Void)?
    /// The folder was re-read: notes may have appeared or finished downloading.
    @ObservationIgnored var onRefreshed: (() -> Void)?
    /// Notes that now show a conflict banner.
    @ObservationIgnored var onConflicts: (([NoteID]) -> Void)?

    init(library: NoteLibrary, style: StyleController, notesDirectory: URL, stylesDirectory: URL, isUsingICloud: Bool) {
        self.library = library
        self.style = style
        self.notesDirectory = notesDirectory
        self.stylesDirectory = stylesDirectory
        self.isUsingICloud = isUsingICloud
        style.onChange = { [weak self] in self?.refreshAllStyles() }
    }

    /// Production wiring: the app's own iCloud container (decision D6), or Application Support
    /// when iCloud is unavailable; DevStyle located only through DevStyleKit.
    static func makeProduction() -> AppModel {
        let fileManager = FileManager.default
        let support = (fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory)
            .appendingPathComponent("DevSticky", isDirectory: true)
        let notes: URL
        let styles: URL
        let ubiquitous: Bool
        if let container = fileManager.url(forUbiquityContainerIdentifier: containerIdentifier) {
            notes = container.appendingPathComponent("Documents", isDirectory: true)
            styles = container.appendingPathComponent("Styles", isDirectory: true)
            ubiquitous = true
        } else {
            notes = support
            styles = support.appendingPathComponent("Styles", isDirectory: true)
            ubiquitous = false
        }
        #if os(macOS)
        let store = FileNoteStore(directory: notes, isUbiquitous: ubiquitous, useSystemTrash: true)
        // The shared DevStyle folder comes from DevStyleKit (App Group containerURL); never a built path.
        let devStyle = DevStyleStore(folder: DSFolder.appGroup(), defaults: UserDefaults.standard)
        #else
        let store = FileNoteStore(directory: notes, isUbiquitous: ubiquitous, useSystemTrash: false)
        // iOS cannot read the App Group: built-in profiles plus what the Mac synced (decision D9).
        let devStyle = DevStyleStore(folder: nil, defaults: nil, install: false, watch: false)
        #endif
        let keyValues = UbiquitousKeyValues(store: NSUbiquitousKeyValueStore.default)
        let style = StyleController(devStyle: devStyle, sync: StyleSync(keyValues: keyValues, stylesDirectory: styles))
        return AppModel(library: NoteLibrary(store: store), style: style, notesDirectory: notes, stylesDirectory: styles, isUsingICloud: ubiquitous)
    }

    // MARK: - Lifecycle

    /// Installs the network-blocking rules before any editor loads, reads the notes, and starts
    /// watching for changes from other devices.
    func start() async {
        guard isReady == false else { return }
        await environment.prepare()
        refresh()
        startWatching()
        isReady = true
    }

    private func startWatching() {
        try? FileManager.default.createDirectory(at: stylesDirectory, withIntermediateDirectories: true)
        let notesWatcher = DirectoryWatcher(url: notesDirectory) { [weak self] in
            Task { @MainActor in self?.refresh() }
        }
        let stylesWatcher = DirectoryWatcher(url: stylesDirectory) { [weak self] in
            Task { @MainActor in self?.style.reloadSynced() }
        }
        notesWatcher.start()
        stylesWatcher.start()
        watchers = [notesWatcher, stylesWatcher]
        if isUsingICloud {
            let monitor = UbiquityDownloadMonitor { [weak self] in self?.refresh() }
            monitor.start()
            downloadMonitor = monitor
        }
        keyValueObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.style.reloadSynced() }
        }
    }

    /// Re-reads the folder, hands changes to open notes, and looks for iCloud conflict versions.
    func refresh() {
        let removed = library.refresh()
        for id in removed {
            editors[id]?.detach()
            editors[id] = nil
        }
        if removed.isEmpty == false { onNotesRemoved?(removed) }
        let found = library.scanConflicts()
        conflicted = Set(library.sessions.compactMap { $0.value.conflict == nil ? nil : $0.key })
        if found.isEmpty == false { onConflicts?(found) }
        onRefreshed?()
    }

    /// Writes every open note now, from Swift state (quit, background). Never waits on JavaScript.
    @discardableResult
    func saveAll() -> Bool {
        library.saveAll()
    }

    // MARK: - Editors

    func editor(for id: NoteID) -> EditorController? {
        if let editor = editors[id] { return editor }
        guard let session = library.session(for: id) else { return nil }
        let editor = EditorController(session: session, environment: environment) { [weak self, weak session] in
            guard let self, let session else { return [] }
            return self.style.sheets(for: session.attributes)
        }
        editors[id] = editor
        return editor
    }

    /// The note's sticky closed: release its web view, save, and forget the session. Returns false if
    /// the text could not be stored; it stays in memory and shows again when the note is opened.
    @discardableResult
    func closeEditor(_ id: NoteID) -> Bool {
        let editor = editors.removeValue(forKey: id)
        // An unanswered conflict splits into two notes on close, so late text would have no clear home.
        let hadConflict = library.sessions[id]?.conflict != nil
        let isStored = library.close(id)
        if hadConflict || isStored == false {
            editor?.detach()
        } else {
            editor?.release { [weak self] in self?.saveLateText(of: editor?.session) }
        }
        if library.sessions[id]?.conflict == nil { conflicted.remove(id) }
        return isStored
    }

    /// The page posted its last keystrokes after its note was closed.
    private func saveLateText(of session: NoteSession?) {
        guard let session, session.isDirty, session.saveNow() == false else { return }
        createNote(from: session.document, problem: "Could not save the last changes")
    }

    /// Stores every open note before the app ends, also those with an unanswered conflict. Returns the
    /// titles of notes whose text could not be stored.
    func secureAll() -> [String] {
        library.secureAll().map { library.sessions[$0]?.title ?? "" }
    }

    private func refreshAllStyles() {
        for editor in editors.values { editor.refreshStyles() }
    }

    // MARK: - Notes

    @discardableResult
    func createNote(color: NoteColor = .default) -> NoteID? {
        do {
            return try library.createNote(color: color)
        } catch {
            errorMessage = "Could not create a note: \(error)"
            return nil
        }
    }

    func deleteNote(_ id: NoteID) {
        editors[id]?.detach()
        editors[id] = nil
        do {
            try library.delete(id)
        } catch {
            errorMessage = "Could not delete the note: \(error)"
        }
    }

    /// Resolves a conflict banner; Keep Both saves the other version as a new note.
    @discardableResult
    func resolveConflict(_ id: NoteID, choice: ConflictChoice) -> NoteID? {
        do {
            let other = try library.resolveConflict(id, choice: choice)
            conflicted.remove(id)
            return other
        } catch {
            errorMessage = "Could not keep the other version: \(error)"
            return nil
        }
    }

    private func createNote(from document: NoteDocument, problem: String) {
        do { try library.createNote(from: document) } catch { errorMessage = "\(problem): \(error)" }
    }
}
