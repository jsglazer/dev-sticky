#if os(macOS)
import AppKit
import DevStyleKit
import Observation
import StickyCore
import StickySession
import SwiftUI

/// What the sticky's SwiftUI content needs to know that lives on the window.
@MainActor
@Observable
final class StickyWindowState {
    var isCollapsed = false
    var color = NoteColor.default
}

/// One sticky window per open note (decision D15). Hosts SwiftUI + the note's web view, applies the
/// per-sticky options (float on top, translucency, collapse), and records its frame in the layout
/// store. It never writes layout into the note file, and never uses setFrameAutosaveName.
@MainActor
final class StickyWindowController: NSWindowController, NSWindowDelegate {
    let id: NoteID
    private let model: AppModel
    private let layout: LayoutStore
    private let editor: EditorController
    private let state = StickyWindowState()
    private var expandedFrame: NSRect
    private var appearanceWatch: NSKeyValueObservation?
    var onClose: ((NoteID) -> Void)?
    var onBecomeKey: ((NoteID) -> Void)?

    init(id: NoteID, editor: EditorController, model: AppModel, layout: LayoutStore, frame: NSRect) {
        self.id = id
        self.editor = editor
        self.model = model
        self.layout = layout
        expandedFrame = frame
        let panel = StickyPanel(contentRect: frame)
        super.init(window: panel)
        panel.delegate = self
        panel.setFrame(frame, display: false)
        panel.minSize = NSSize(width: WindowGeometry.minimumSize.width, height: WindowGeometry.minimumSize.height)
        panel.onZoom = { [weak self] in self?.toggleCollapsed() }
        let content = StickyContentView(model: model, session: editor.session, editor: editor, state: state) { [weak self] title in
            self?.window?.title = title
        } colorChanged: { [weak self] in
            self?.applyColor()
        }
        // The controller owns the window's size, never SwiftUI. A hosting view that is the window's
        // own contentView can resize the window to its content's fitting size; collapsed,
        // that content (a bare Spacer) fits in 0 x 0, so the sticky shrank to zero width, vanished
        // and could not be expanded. Hosting it inside a plain autoresizing container stops that.
        let host = NSHostingView(rootView: content.devStyle(model.style.devStyle))
        host.sizingOptions = []
        let container = NSView(frame: NSRect(origin: .zero, size: panel.contentLayoutRect.size))
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container
        panel.title = editor.session.title
        let dot = NSTitlebarAccessoryViewController()
        dot.layoutAttribute = .trailing
        dot.view = NSHostingView(rootView: NoteColorDot(state: state))
        dot.view.frame.size = NSSize(width: 20, height: 16)
        panel.addTitlebarAccessoryViewController(dot)
        applyOptions()
        applyColor()
        appearanceWatch = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.applyColor() }
        }
        if layout.layout(for: id)?.isCollapsed == true { setCollapsed(true, animate: false) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: - Showing and hiding

    func show(focus: Bool) {
        if state.isCollapsed == false { _ = editor.attach() }
        if focus {
            window?.makeKeyAndOrderFront(nil)
            editor.focus()
        } else {
            window?.orderFront(nil)
        }
    }

    /// Show/Hide All: hide the window and release its web view (Swift keeps the text).
    func hide() {
        window?.orderOut(nil)
        editor.release()
    }

    var isVisible: Bool { window?.isVisible ?? false }

    // MARK: - Options

    var currentLayout: NoteLayout { layout.layout(for: id) ?? NoteLayout() }

    func toggleFloatOnTop() {
        layout.update(id) { $0.floatsOnTop.toggle() }
        applyOptions()
    }

    func toggleTranslucent() {
        layout.update(id) { $0.isTranslucent.toggle() }
        applyOptions()
    }

    func toggleCollapsed() {
        setCollapsed(state.isCollapsed == false, animate: true)
    }

    private func applyOptions() {
        let options = currentLayout
        window?.level = options.floatsOnTop ? .floating : .normal
        (window as? NSPanel)?.isFloatingPanel = options.floatsOnTop
        window?.alphaValue = options.alpha
    }

    /// The title bar has the profile's background, as the editor page does, and light or dark text
    /// to match it. The content keeps the system's appearance, which picks the profile.
    func applyColor() {
        guard let window else { return }
        let system = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) ?? .aqua
        let theme = model.style.theme(for: system == .darkAqua ? .dark : .light)
        window.backgroundColor = theme.platformColor("editor-bg")
        window.contentView?.appearance = NSAppearance(named: system)
        window.appearance = NSAppearance(named: theme.hasDarkBackground ? .darkAqua : .aqua)
        state.color = editor.session.attributes.effectiveColor
    }

    private func setCollapsed(_ collapsed: Bool, animate: Bool) {
        guard let window else { return }
        if collapsed {
            if state.isCollapsed == false { expandedFrame = window.frame }
            let titleHeight = window.frame.height - window.contentLayoutRect.height
            let frame = NSRect(WindowGeometry.collapsedFrame(expanded: Rect(expandedFrame), titleHeight: titleHeight))
            state.isCollapsed = true
            // Stay resizable: AppKit ignores a title-bar double-click (zoom) on a window that can't
            // resize, so a collapsed bar could not be double-clicked open. Pin the height instead;
            // the width can still be dragged.
            window.minSize = NSSize(width: WindowGeometry.minimumSize.width, height: titleHeight)
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: titleHeight)
            window.setFrame(frame, display: true, animate: animate)
            editor.release()
        } else {
            state.isCollapsed = false
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            window.minSize = NSSize(width: WindowGeometry.minimumSize.width, height: WindowGeometry.minimumSize.height)
            let frame = NSRect(WindowGeometry.expandedFrame(bar: Rect(window.frame), expanded: Rect(expandedFrame)))
            window.setFrame(frame, display: true, animate: animate)
            _ = editor.attach()
        }
        layout.update(id) { $0.isCollapsed = collapsed }
    }

    // MARK: - NSWindowDelegate

    func windowDidMove(_ notification: Notification) { recordFrame() }
    func windowDidResize(_ notification: Notification) { recordFrame() }

    func windowDidBecomeKey(_ notification: Notification) { onBecomeKey?(id) }

    func windowDidResignKey(_ notification: Notification) {
        editor.requestFlush()
    }

    func windowWillClose(_ notification: Notification) {
        layout.update(id) { $0.isOpen = false }
        onClose?(id)
    }

    /// Frames go to the per-device layout store only (decision D8). A collapsed sticky keeps
    /// recording its expanded frame, moved to where the collapsed bar is now.
    private func recordFrame() {
        guard let window else { return }
        var frame = window.frame
        if state.isCollapsed {
            frame = NSRect(WindowGeometry.expandedFrame(bar: Rect(frame), expanded: Rect(expandedFrame)))
            expandedFrame = frame
        }
        // Never persist a degenerate frame (earlier builds saved width 0 for collapsed stickies).
        guard frame.width >= WindowGeometry.minimumSize.width, frame.height >= WindowGeometry.minimumSize.height else { return }
        layout.update(id) { $0.frame = Rect(frame) }
    }
}

/// The content of a sticky: the conflict banner (when there is one) above the editor.
struct StickyContentView: View {
    let model: AppModel
    let session: NoteSession
    let editor: EditorController
    let state: StickyWindowState
    let titleChanged: (String) -> Void
    let colorChanged: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let conflict = session.conflict {
                ConflictBanner(conflict: conflict) { choice in
                    model.resolveConflict(session.id, choice: choice)
                }
            }
            if state.isCollapsed == false {
                EditorView(controller: editor)
            } else {
                Spacer(minLength: 0)
            }
        }
        .onAppear { titleChanged(session.title) }
        .onChange(of: session.title) { _, title in titleChanged(title) }
        .onChange(of: session.attributes.effectiveColor) { _, _ in colorChanged() }
        .onChange(of: model.style.revision) { _, _ in colorChanged() }
    }
}

/// The note's colour in the title bar, also on a collapsed sticky.
struct NoteColorDot: View {
    let state: StickyWindowState

    var body: some View {
        Circle()
            .fill(state.color.tint)
            .overlay(Circle().strokeBorder(.primary.opacity(0.35), lineWidth: 0.5))
            .frame(width: 9, height: 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .help(state.color.displayName)
            .accessibilityLabel("Note colour: \(state.color.displayName)")
    }
}

extension Rect {
    init(_ rect: NSRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }
}

extension NSRect {
    init(_ rect: Rect) {
        self.init(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
    }
}
#endif
