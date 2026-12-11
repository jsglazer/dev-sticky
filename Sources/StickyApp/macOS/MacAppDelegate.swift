#if os(macOS)
import AppKit
import StickySession

/// macOS lifecycle. Quitting saves every open note synchronously from Swift state; nothing on that
/// path calls into JavaScript (builder constraint).
@MainActor
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel
    let windows: StickyWindowManager
    private var hotKey: HotKey?

    override init() {
        let model = AppModel.makeProduction()
        self.model = model
        windows = StickyWindowManager(model: model, layout: LayoutStore(fileURL: LayoutStore.defaultURL()))
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            self?.windows.newSticky()
        }
        Task {
            await model.start()
            windows.restore()
            if model.library.notes.isEmpty, model.library.pending.isEmpty { windows.newSticky() }
        }
    }

    /// Clicking the Dock icon with no sticky on screen shows them (or makes the first one).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if flag == false {
            if windows.openIDs.isEmpty { windows.newSticky() } else if windows.isHidingAll { windows.toggleAll() }
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.saveAll() // synchronous, from Swift state
        return .terminateNow
    }

    /// Catches changes the folder watcher cannot see (a file rewritten in place).
    func applicationDidBecomeActive(_ notification: Notification) {
        if model.isReady { model.refresh() }
    }

    func applicationWillResignActive(_ notification: Notification) {
        model.saveAll()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.unregister()
    }
}
#endif
