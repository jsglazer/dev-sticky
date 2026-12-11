import SwiftUI

/// dev-sticky: Markdown stickies with inline math, synced through iCloud.
@main
struct StickyApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("dev-sticky", systemImage: "note.text") {
            MenuBarContent(model: delegate.model, windows: delegate.windows)
        }
        Settings {
            SettingsView(model: delegate.model)
                .devStyle(delegate.model.style.devStyle)
        }
        .commands { StickyCommands(model: delegate.model, windows: delegate.windows) }
    }
    #else
    @State private var model = AppModel.makeProduction()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            IOSRootView(model: model)
                .devStyle(model.style.devStyle)
                .task { await model.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            // going to the background saves every open note synchronously from Swift state;
            // nothing here calls into JavaScript (builder constraint)
            if phase != .active { model.saveAll() }
            if phase == .active { model.refresh() }
        }
    }
    #endif
}
