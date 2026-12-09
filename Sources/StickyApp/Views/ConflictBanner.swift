import DevStyleKit
import StickyCore
import StickySession
import SwiftUI

/// Shown on a sticky whose note changed on another device in a way that could not be merged (D17).
struct ConflictBanner: View {
    let conflict: NoteConflict
    let resolve: (ConflictChoice) -> Void
    @Environment(\.dsTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(theme.color("warning"))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button("Keep Mine") { resolve(.keepMine) }
                Button("Keep Theirs") { resolve(.keepTheirs) }
                Button("Keep Both") { resolve(.keepBoth) }
            }
            .controlSize(.small)
            .buttonStyle(.bordered)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.color("panel").opacity(0.95))
    }

    private var message: String {
        let from = conflict.versionToken == nil ? "another device" : "another device (iCloud kept both)"
        if conflict.attributeConflicts.isEmpty { return "This note was also changed on \(from)." }
        return "This note's \(conflict.attributeConflicts.joined(separator: ", ")) also changed on \(from)."
    }
}
