#if os(macOS)
import AppKit

/// A sticky's window (decision D15): a small-title-bar panel that stays visible when the app is not
/// active. Double-clicking the title bar (the system "zoom" action) collapses or expands the sticky.
final class StickyPanel: NSPanel {
    var onZoom: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isFloatingPanel = false
        isReleasedWhenClosed = false
        titlebarAppearsTransparent = true
        collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
        tabbingMode = .disallowed
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func zoom(_ sender: Any?) {
        if let onZoom { onZoom() } else { super.zoom(sender) }
    }

    /// Escape collapses or expands the sticky. A panel would close itself. Holding the key toggles once.
    override func cancelOperation(_ sender: Any?) {
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        onZoom?()
    }
}
#endif
