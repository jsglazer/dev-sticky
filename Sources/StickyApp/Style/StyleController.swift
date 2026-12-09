import DevStyleKit
import Foundation
import Observation
import StickyCore
import StickySession

/// The global look of every sticky (decisions D9, D10).
///
/// macOS: DevStyleKit's store follows the shared DevStyle folder, located only by DevStyleKit
/// (`DSFolder.appGroup()`); the chosen profile ids and the follow setting are published to the
/// app's iCloud key-value store, and a custom profile's CSS is copied to the container's `Styles/`
/// folder so iPhone and iPad can show it.
/// iOS: no App Group; the profile ids come from the key-value store and custom profiles from
/// `Styles/`, with DevStyle's built-in profiles as the fallback.
@MainActor
@Observable
final class StyleController {
    /// DevStyleKit's store (macOS: the shared folder; iOS: built-ins only).
    let devStyle: DevStyleStore
    private(set) var globalCSS: String
    /// Bumped whenever anything an editor shows changes, so open editors re-send their styles.
    private(set) var revision = 0

    @ObservationIgnored private let sync: StyleSync
    @ObservationIgnored private var syncedLight: String?
    @ObservationIgnored private var syncedDark: String?
    @ObservationIgnored var onChange: (() -> Void)?

    init(devStyle: DevStyleStore, sync: StyleSync) {
        self.devStyle = devStyle
        self.sync = sync
        globalCSS = sync.readGlobalCSS()
        syncedLight = sync.lightProfileID
        syncedDark = sync.darkProfileID
        publish()
        observeDevStyle()
    }

    /// The sheets for one note, in cascade order (ds-profile, user-global, user-note).
    func sheets(for attributes: NoteAttributes) -> [StyleSheet] {
        StyleCascade.sheets(profileCSS: profileCSS(), globalCSS: globalCSS, noteCSS: attributes.css)
    }

    /// The light and dark profiles as one sheet: one profile when both slots agree, otherwise
    /// each inside its `prefers-color-scheme` block so the page follows the system appearance.
    func profileCSS() -> String {
        let light = theme(for: .light).profile.css
        let dark = theme(for: .dark).profile.css
        if light == dark { return light }
        return "@media (prefers-color-scheme: light) {\n\(light)\n}\n@media (prefers-color-scheme: dark) {\n\(dark)\n}"
    }

    func theme(for appearance: DSAppearance) -> DSTheme {
        #if os(macOS)
        return devStyle.theme(for: appearance)
        #else
        let id = appearance == .light ? syncedLight : syncedDark
        guard let id else { return devStyle.theme(for: appearance) }
        if let builtin = DSGenerated.builtinProfiles[id] {
            return DSTheme(profile: DSProfileParser.parse(id: id, css: builtin))
        }
        if let css = sync.readProfileCSS(id) {
            return DSTheme(profile: DSProfileParser.parse(id: id, css: css))
        }
        return devStyle.theme(for: appearance)
        #endif
    }

    // MARK: - Global CSS

    func setGlobalCSS(_ css: String) {
        guard css != globalCSS else { return }
        globalCSS = css
        try? sync.writeGlobalCSS(css)
        changed()
    }

    /// Another device changed the key-value store or the Styles folder.
    func reloadSynced() {
        let css = sync.readGlobalCSS()
        let light = sync.lightProfileID
        let dark = sync.darkProfileID
        guard css != globalCSS || light != syncedLight || dark != syncedDark else { return }
        globalCSS = css
        syncedLight = light
        syncedDark = dark
        changed()
    }

    var followsSharedStyle: Bool {
        get { sync.followShared }
        set {
            sync.followShared = newValue
            #if os(macOS)
            devStyle.setFollowsShared(newValue)
            #endif
            changed()
        }
    }

    // MARK: - Publishing (macOS)

    private func observeDevStyle() {
        withObservationTracking {
            _ = devStyle.light
            _ = devStyle.dark
            _ = devStyle.preference
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.publish()
                self?.changed()
                self?.observeDevStyle()
            }
        }
    }

    /// The Mac writes what it shows to the synced stores. iOS only reads them.
    private func publish() {
        #if os(macOS)
        sync.followShared = devStyle.followsShared || devStyle.canShare == false
        for appearance in [DSAppearance.light, .dark] {
            let profile = devStyle.theme(for: appearance).profile
            if appearance == .light { sync.lightProfileID = profile.id } else { sync.darkProfileID = profile.id }
            if DSGenerated.builtinProfiles[profile.id] == nil { try? sync.publishProfileCSS(profile.css, id: profile.id) }
        }
        #endif
    }

    private func changed() {
        revision += 1
        onChange?()
    }
}
