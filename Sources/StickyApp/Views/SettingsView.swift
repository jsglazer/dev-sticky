import DevStyleKit
import StickyCore
import SwiftUI

/// Settings: the DevStyle profile (with "Follow shared style" on the Mac) and the global CSS, which
/// syncs to every device (decision D9).
struct SettingsView: View {
    let model: AppModel
    @State private var globalCSS = ""

    var body: some View {
        Form {
            #if os(macOS)
            DSStyleSettingsSection(store: model.style.devStyle, appName: "dev-sticky")
            #else
            Section("Style") {
                Text("iPhone and iPad use the DevStyle profile chosen on your Mac (synced through iCloud), or DevStyle's default.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            #endif
            Section("Global CSS") {
                TextEditor(text: $globalCSS)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 160)
                Text("Applies to every sticky, after the DevStyle profile; a note's own CSS comes last. Remote URLs and @import are blocked.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Apply") { model.style.setGlobalCSS(globalCSS) }
            }
            Section("Storage") {
                Text(model.isUsingICloud ? "Notes sync through iCloud." : "iCloud is unavailable: notes are stored on this device only.")
                    .font(.caption)
            }
        }
        .formStyle(.grouped)
        .onAppear { globalCSS = model.style.globalCSS }
        #if os(macOS)
        .frame(width: 520, height: 520)
        #endif
    }
}
