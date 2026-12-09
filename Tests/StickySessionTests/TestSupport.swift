import Foundation
import StickyCore
@testable import StickySession

/// A fresh temp folder per test (a unique name under the system temp directory, which the OS
/// cleans). It is not removed on release: Swift may release a local before the test's last use of
/// the store that points into it.
final class TempFolder {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("dev-sticky-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func write(_ name: String, _ text: String) throws {
        try Data(text.utf8).write(to: url.appendingPathComponent(name))
    }

    func read(_ name: String) throws -> String {
        try String(contentsOf: url.appendingPathComponent(name), encoding: .utf8)
    }
}

/// A save timer fired by hand.
@MainActor
final class ManualTimer: SaveTimer {
    private(set) var action: (@MainActor () -> Void)?
    private(set) var lastDelay: TimeInterval?

    func restart(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        lastDelay = delay
        self.action = action
    }

    func cancel() { action = nil }

    var isPending: Bool { action != nil }

    func fire() {
        let pending = action
        action = nil
        pending?()
    }
}

/// Records what the session asked of the editor, and can play an editor that holds unsent text.
@MainActor
final class RecordingEditor: NoteEditorSink {
    var text: String
    private(set) var edits: [TextEdit] = []
    private(set) var reloads: [String] = []
    private(set) var attributeChanges: [NoteAttributes] = []
    /// When set, the editor holds this (an unsent keystroke) and refuses remote edits.
    var unsentText: String?
    weak var session: NoteSession?

    init(text: String) {
        self.text = text
    }

    /// The user types: the editor's text changes and is posted to the session.
    func type(_ newText: String) {
        text = newText
        session?.editorChanged(body: newText)
    }

    func applyRemoteEdit(_ edit: TextEdit, baseText: String) {
        if let unsent = unsentText {
            // what editor.js does: post its text, then report the refusal
            unsentText = nil
            text = unsent
            session?.editorChanged(body: unsent)
            session?.editorRejectedRemote()
            return
        }
        guard baseText == text, let applied = edit.applied(to: text) else { return }
        edits.append(edit)
        text = applied
    }

    func reload(body: String) {
        reloads.append(body)
        text = body
    }

    func attributesChanged(_ attributes: NoteAttributes) {
        attributeChanges.append(attributes)
    }
}

/// An in-memory key-value store.
final class MemoryKeyValues: KeyValueStoring {
    var values: [String: String] = [:]
    func string(forKey key: String) -> String? { values[key] }
    func set(_ value: String?, forKey key: String) { values[key] = value }
}

/// A sequence of fixed UUIDs.
final class UUIDSequence: @unchecked Sendable {
    private var next = 1
    func make() -> UUID {
        defer { next += 1 }
        return UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", next)) ?? UUID()
    }
}
