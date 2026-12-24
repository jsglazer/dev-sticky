#if os(iOS)
import DevStyleKit
import StickyCore
import StickySession
import SwiftUI

/// iPhone and iPad (decision D16): a list of notes tinted by colour, and the same CodeMirror editor
/// in the detail. Create, edit, recolour and delete; no widgets and no window geometry.
struct IOSRootView: View {
    let model: AppModel
    @State private var selection: NoteID?
    @State private var showingSettings = false

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(model.library.notes) { note in
                    NavigationLink(value: note.id) {
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(note.color.tint)
                                .frame(width: 6)
                            Text(note.title).lineLimit(2)
                            if model.conflicted.contains(note.id) {
                                Spacer()
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                        }
                    }
                    .listRowBackground(note.color.tint.opacity(0.25))
                }
                .onDelete { offsets in
                    let ids = offsets.map { model.library.notes[$0].id }
                    for id in ids {
                        if selection == id { selection = nil }
                        model.deleteNote(id)
                    }
                }
            }
            .navigationTitle("Stickies")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        selection = model.createNote()
                    } label: {
                        Label("New Sticky", systemImage: "square.and.pencil")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Settings") { showingSettings = true }
                }
            }
            .refreshable { model.refresh() }
        } detail: {
            if let id = selection, let editor = model.editor(for: id) {
                NoteDetailView(model: model, editor: editor) { selection = nil }
                    .id(id)
            } else {
                ContentUnavailableView("No Sticky Selected", systemImage: "note.text")
            }
        }
        .onChange(of: selection) { old, _ in
            // the note left the screen: save it and release its web view (decision D4)
            if let old { model.closeEditor(old) }
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                SettingsView(model: model)
                    .toolbar { Button("Done") { showingSettings = false } }
            }
        }
    }
}

/// One note on iOS: the conflict banner, the editor, and colour / CSS / delete in the toolbar.
struct NoteDetailView: View {
    let model: AppModel
    let editor: EditorController
    let deleted: () -> Void
    @State private var editingCSS = false
    @Environment(\.colorScheme) private var colorScheme

    private var theme: DSTheme { model.style.theme(for: colorScheme == .dark ? .dark : .light) }
    private var session: NoteSession { editor.session }

    var body: some View {
        VStack(spacing: 0) {
            if let conflict = session.conflict {
                ConflictBanner(conflict: conflict) { choice in
                    model.resolveConflict(session.id, choice: choice)
                }
            }
            EditorView(controller: editor)
        }
        .background(theme.color("editor-bg").ignoresSafeArea())
        .toolbarBackground(theme.color("editor-bg"), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(theme.hasDarkBackground ? .dark : .light, for: .navigationBar)
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                NoteColorMenu(current: session.attributes.effectiveColor) { session.setColor($0) }
                Menu {
                    Button("Edit Note CSS…") { editingCSS = true }
                    Button("Delete Note", role: .destructive) {
                        let id = session.id
                        deleted()
                        model.deleteNote(id)
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $editingCSS) {
            NoteCSSEditor(session: session) { editingCSS = false }
        }
    }
}
#endif
