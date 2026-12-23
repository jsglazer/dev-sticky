#if os(macOS)
import AppKit
import Observation
import StickyCore
import StickySession
import SwiftUI

/// All sticky windows on this Mac: opening, restoring frames onto connected screens, Show/Hide All,
/// and the per-sticky commands for the key sticky.
@MainActor
@Observable
final class StickyWindowManager {
    private let model: AppModel
    @ObservationIgnored let layout: LayoutStore
    @ObservationIgnored private var controllers: [NoteID: StickyWindowController] = [:]
    private var visibility = VisibilityToggle()
    /// The sticky the Note menu acts on.
    private(set) var keyStickyID: NoteID?
    private(set) var openIDs: Set<NoteID> = []
    /// Notes iCloud was still downloading at launch; each opens when its file arrives.
    @ObservationIgnored private var awaitingDownload: Set<NoteID> = []

    init(model: AppModel, layout: LayoutStore) {
        self.model = model
        self.layout = layout
        model.onNotesRemoved = { [weak self] ids in
            for id in ids { self?.forgetWindow(id) }
        }
        model.onConflicts = { [weak self] ids in
            for id in ids { self?.open(id, focus: false) }
        }
        model.onRefreshed = { [weak self] in self?.openDownloaded() }
    }

    /// Opens every note at launch, including ones closed last time. Notes still downloading from iCloud
    /// open as they arrive, and keep their saved layout until then.
    func restore() {
        let ids = model.library.notes.map(\.id)
        awaitingDownload = model.library.pending.subtracting(ids)
        layout.prune(keeping: awaitingDownload.union(ids))
        for id in ids { open(id, focus: false) }
    }

    private func openDownloaded() {
        guard awaitingDownload.isEmpty == false else { return }
        let arrived = awaitingDownload.intersection(model.library.notes.map(\.id))
        awaitingDownload.subtract(arrived)
        for id in arrived.sorted() { open(id, focus: false) }
    }

    // MARK: - Opening

    func open(_ id: NoteID, focus: Bool = true) {
        if let controller = controllers[id] {
            visibility.didShow(id)
            controller.show(focus: focus)
            return
        }
        guard let editor = model.editor(for: id) else { return }
        let frame = NSRect(restoredFrame(for: id))
        let controller = StickyWindowController(id: id, editor: editor, model: model, layout: layout, frame: frame)
        controller.onClose = { [weak self] closed in self?.windowClosed(closed) }
        controller.onBecomeKey = { [weak self] key in self?.keyStickyID = key }
        controllers[id] = controller
        openIDs.insert(id)
        layout.update(id) { $0.isOpen = true }
        visibility.didShow(id)
        controller.show(focus: focus)
    }

    func newSticky() {
        guard let id = model.createNote() else { return }
        open(id, focus: true)
    }

    /// The saved frame fitted onto a connected screen (decision D8), or a cascaded default.
    private func restoredFrame(for id: NoteID) -> Rect {
        let screens = NSScreen.screens.map { Rect($0.visibleFrame) }
        if let saved = layout.layout(for: id)?.frame {
            return WindowGeometry.fit(saved, screens: screens)
        }
        let main = screens.first ?? Rect(x: 0, y: 0, width: 1280, height: 800)
        return WindowGeometry.cascadeFrame(index: controllers.count, screen: main)
    }

    private func windowClosed(_ id: NoteID) {
        guard let controller = controllers[id] else { return }
        controllers[id] = nil
        openIDs.remove(id)
        if keyStickyID == id { keyStickyID = nil }
        controller.window?.delegate = nil
        let title = model.library.sessions[id]?.title ?? ""
        guard model.closeEditor(id) == false else { return }
        let alert = NSAlert()
        alert.messageText = "“\(title)” could not be saved."
        alert.informativeText = "Its text is kept until you quit DevSticky. Open the sticky again to copy it or to try once more."
        alert.runModal()
    }

    /// The note was deleted (here or on another device): close its window without touching layout.
    private func forgetWindow(_ id: NoteID) {
        guard let controller = controllers[id] else { return }
        controllers[id] = nil
        openIDs.remove(id)
        controller.onClose = nil
        controller.close()
        layout.remove(id)
    }

    // MARK: - Show/Hide All (decision D18)

    var isHidingAll: Bool { visibility.isHidingAll }

    func toggleAll() {
        let visible = controllers.keys.sorted().filter { controllers[$0]?.isVisible == true }
        switch visibility.toggle(visible: visible, open: controllers.keys.sorted()) {
        case let .hide(ids):
            for id in ids { controllers[id]?.hide() }
        case let .show(ids):
            for id in ids { controllers[id]?.show(focus: false) }
            NSApp.activate(ignoringOtherApps: true)
        case .none:
            break
        }
    }

    // MARK: - Key-sticky commands

    var keyController: StickyWindowController? { keyStickyID.flatMap { controllers[$0] } }

    func setColor(_ color: NoteColor) {
        guard let id = keyStickyID else { return }
        model.library.sessions[id]?.setColor(color)
        controllers[id]?.applyColor()
    }

    /// Opens the note's CSS editor as a sheet on its sticky.
    func editCSS() {
        guard let id = keyStickyID, let session = model.library.sessions[id], let window = controllers[id]?.window else { return }
        let sheet = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 320), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        sheet.contentView = NSHostingView(rootView: NoteCSSEditor(session: session) { [weak window, weak sheet] in
            if let sheet { window?.endSheet(sheet) }
        }.devStyle(model.style.devStyle))
        window.beginSheet(sheet)
    }

    func deleteKeySticky() {
        guard let id = keyStickyID else { return }
        forgetWindow(id)
        keyStickyID = nil
        model.deleteNote(id)
    }
}
#endif
