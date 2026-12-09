import StickySession
import SwiftUI

/// Edits a note's own CSS (`@layer user-note`, applied last). Remote URLs and @import are removed
/// before the CSS reaches the page.
struct NoteCSSEditor: View {
    let session: NoteSession
    let close: () -> Void
    @State private var text: String

    init(session: NoteSession, close: @escaping () -> Void) {
        self.session = session
        self.close = close
        _text = State(initialValue: session.attributes.css)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CSS for “\(session.title)”").font(.headline)
            Text("Applied after the DevStyle profile and your global CSS. Remote URLs and @import are blocked.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(minWidth: 320, minHeight: 200)
                .border(Color.secondary.opacity(0.3))
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { close() }
                Button("Save") {
                    session.setNoteCSS(text)
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
    }
}
