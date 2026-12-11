#if os(macOS)
import StickyCore
import SwiftUI

/// File ▸ New Sticky, the Note menu (acts on the key sticky), the Stickies menu (every note) and Window ▸ Show/Hide All Stickies.
struct StickyCommands: Commands {
    let model: AppModel
    let windows: StickyWindowManager

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Sticky") { windows.newSticky() }
                .keyboardShortcut("n")
        }
        CommandMenu("Note") {
            Menu("Colour") {
                ForEach(NoteColor.allCases, id: \.self) { color in
                    Button(color.displayName) { windows.setColor(color) }
                }
            }
            Button("Edit Note CSS…") { windows.editCSS() }
            Divider()
            Button("Float on Top") { windows.keyController?.toggleFloatOnTop() }
                .keyboardShortcut("t", modifiers: [.command, .option])
            Button("Translucent") { windows.keyController?.toggleTranslucent() }
            Button("Collapse / Expand") { windows.keyController?.toggleCollapsed() }
                .keyboardShortcut("m", modifiers: [.command, .option])
            Divider()
            Button("Delete Note") { windows.deleteKeySticky() }
                .keyboardShortcut(.delete, modifiers: [.command])
        }
        CommandMenu("Stickies") {
            NoteListItems(model: model, windows: windows)
        }
        CommandGroup(after: .windowArrangement) {
            Button("Show/Hide All Stickies") { windows.toggleAll() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
        }
    }
}

/// Every note by title, with a dot on the open ones; choosing one opens its sticky or brings it to the
/// front. A View (not inline in the Commands) so the menus follow the library as notes change.
struct NoteListItems: View {
    let model: AppModel
    let windows: StickyWindowManager

    var body: some View {
        if model.library.notes.isEmpty { Text("No Stickies") }
        ForEach(model.library.notes.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) { note in
            Button {
                NSApp.activate(ignoringOtherApps: true)
                windows.open(note.id)
            } label: {
                Text(windows.openIDs.contains(note.id) ? "● \(note.title)" : note.title)
            }
        }
    }
}

/// The menu-bar extra: New Sticky, Show/Hide All and the note list (decision D15).
struct MenuBarContent: View {
    let model: AppModel
    let windows: StickyWindowManager

    var body: some View {
        Button("New Sticky") { windows.newSticky() }
        Button(windows.isHidingAll ? "Show All Stickies" : "Hide All Stickies") { windows.toggleAll() }
        Divider()
        NoteListItems(model: model, windows: windows)
        Divider()
        SettingsLink { Text("Settings…") }
        Button("Quit dev-sticky") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
#endif
