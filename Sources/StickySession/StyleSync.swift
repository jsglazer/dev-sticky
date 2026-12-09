import Foundation

/// A key-value store: `NSUbiquitousKeyValueStore` in the app, a dictionary in tests.
public protocol KeyValueStoring: AnyObject {
    func string(forKey key: String) -> String?
    func set(_ value: String?, forKey key: String)
}

/// The global style choice, synced through the app's own iCloud storage (decision D9), so iPhone
/// and iPad get what the Mac chose without the DevStyle App Group (which iOS cannot read):
///
/// - Key-value store: whether to follow the shared DevStyle choice, and the light and dark profile ids.
/// - `Styles/` in the iCloud container: `global.css` (the user's global CSS) and
///   `profile-<id>.css` copies of custom (non built-in) DevStyle profiles the Mac uses.
///
/// Both stores are injected; no test touches the real key-value store or container.
public final class StyleSync {
    public enum Key {
        public static let followShared = "style.followShared"
        public static let lightProfile = "style.lightProfile"
        public static let darkProfile = "style.darkProfile"
    }

    private let keyValues: KeyValueStoring
    public let stylesDirectory: URL

    public init(keyValues: KeyValueStoring, stylesDirectory: URL) {
        self.keyValues = keyValues
        self.stylesDirectory = stylesDirectory
    }

    // MARK: - Profile choice

    /// "Follow shared style" (default on) or "Use my own".
    public var followShared: Bool {
        get { keyValues.string(forKey: Key.followShared) != "0" }
        set { keyValues.set(newValue ? "1" : "0", forKey: Key.followShared) }
    }

    public var lightProfileID: String? {
        get { keyValues.string(forKey: Key.lightProfile).flatMap(Self.validID) }
        set { keyValues.set(newValue.flatMap(Self.validID), forKey: Key.lightProfile) }
    }

    public var darkProfileID: String? {
        get { keyValues.string(forKey: Key.darkProfile).flatMap(Self.validID) }
        set { keyValues.set(newValue.flatMap(Self.validID), forKey: Key.darkProfile) }
    }

    /// DevStyle profile ids are `[a-z0-9-]+`; anything else is ignored (it names a file below).
    static func validID(_ id: String) -> String? {
        id.isEmpty == false && id.allSatisfy({ ($0.isLetter && $0.isLowercase && $0.isASCII) || $0.isNumber || $0 == "-" }) ? id : nil
    }

    // MARK: - Files

    public var globalCSSURL: URL { stylesDirectory.appendingPathComponent("global.css") }

    public func profileCSSURL(_ id: String) -> URL? {
        Self.validID(id).map { stylesDirectory.appendingPathComponent("profile-\($0).css") }
    }

    public func readGlobalCSS() -> String {
        coordinatedRead(globalCSSURL) ?? ""
    }

    public func writeGlobalCSS(_ css: String) throws {
        try coordinatedWrite(globalCSSURL, text: css)
    }

    /// The synced copy of a custom profile, for devices without the DevStyle folder.
    public func readProfileCSS(_ id: String) -> String? {
        profileCSSURL(id).flatMap(coordinatedRead)
    }

    /// The Mac publishes a custom profile it uses, so iOS can show it. Unchanged copies are not rewritten.
    public func publishProfileCSS(_ css: String, id: String) throws {
        guard let url = profileCSSURL(id) else { return }
        if coordinatedRead(url) == css { return }
        try coordinatedWrite(url, text: css)
    }

    private func coordinatedRead(_ url: URL) -> String? {
        var text: String?
        var error: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &error) { url in
            text = try? String(contentsOf: url, encoding: .utf8)
        }
        return text
    }

    private func coordinatedWrite(_ url: URL, text: String) throws {
        try FileManager.default.createDirectory(at: stylesDirectory, withIntermediateDirectories: true)
        var outcome: Error?
        var error: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &error) { url in
            do { try Data(text.utf8).write(to: url, options: [.atomic]) } catch { outcome = error }
        }
        if let error { throw error }
        if let outcome { throw outcome }
    }
}
