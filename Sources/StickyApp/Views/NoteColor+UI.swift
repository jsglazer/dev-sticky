import DevStyleKit
import StickyCore
import SwiftUI

extension DSTheme {
    /// Whether the note background is dark, whichever appearance the profile is used for.
    var hasDarkBackground: Bool {
        let color = dsColor("editor-bg")
        return 0.299 * color.red + 0.587 * color.green + 0.114 * color.blue < 0.5
    }
}

/// The note tints, matching `--sticky-tint` in Resources/Editor/app-base.css. A note's colour is
/// user content, shown as a dot; the background comes from the DevStyle profile.
extension NoteColor {
    var tint: Color {
        switch self {
        case .yellow: Color(red: 0.969, green: 0.843, blue: 0.286)
        case .blue: Color(red: 0.498, green: 0.698, blue: 0.941)
        case .green: Color(red: 0.561, green: 0.820, blue: 0.541)
        case .pink: Color(red: 0.949, green: 0.608, blue: 0.753)
        case .purple: Color(red: 0.725, green: 0.604, blue: 0.941)
        case .orange: Color(red: 0.961, green: 0.671, blue: 0.369)
        case .gray: Color(red: 0.659, green: 0.659, blue: 0.659)
        }
    }
}

/// A colour picker menu for one note.
struct NoteColorMenu: View {
    let current: NoteColor
    let choose: (NoteColor) -> Void

    var body: some View {
        Menu {
            ForEach(NoteColor.allCases, id: \.self) { color in
                Button {
                    choose(color)
                } label: {
                    if color == current {
                        Label(color.displayName, systemImage: "checkmark")
                    } else {
                        Text(color.displayName)
                    }
                }
            }
        } label: {
            Label("Colour", systemImage: "paintpalette")
        }
    }
}
