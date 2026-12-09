import Foundation
import StickyCore

/// The per-device layout file (decision D8): a JSON `LayoutState` in Application Support, never in
/// the iCloud container and never in a note file. The URL is injected so tests use a temp folder.
@MainActor
public final class LayoutStore {
    public let fileURL: URL
    public private(set) var state: LayoutState

    public init(fileURL: URL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL), let decoded = try? JSONDecoder().decode(LayoutState.self, from: data) {
            state = decoded
        } else {
            state = LayoutState()
        }
    }

    /// `<Application Support>/DevSticky/layout.json` for this device.
    public static func defaultURL() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("DevSticky", isDirectory: true).appendingPathComponent("layout.json")
    }

    public func layout(for id: NoteID) -> NoteLayout? { state[id] }

    public func update(_ id: NoteID, _ change: (inout NoteLayout) -> Void) {
        var layout = state[id] ?? NoteLayout()
        change(&layout)
        guard state[id] != layout else { return }
        state[id] = layout
        save()
    }

    public func remove(_ id: NoteID) {
        guard state[id] != nil else { return }
        state[id] = nil
        save()
    }

    public func prune(keeping ids: Set<NoteID>) {
        let before = state
        state.prune(keeping: ids)
        if state != before { save() }
    }

    public func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: [.atomic])
    }
}
