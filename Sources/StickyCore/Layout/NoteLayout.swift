/// Per-device window state for one sticky (decision D8). Stored only in the local layout file in
/// Application Support, keyed by note id; never synced and never written into a note file.
public struct NoteLayout: Equatable, Sendable, Codable {
    /// The expanded frame (a collapsed sticky keeps its expanded frame here).
    public var frame: Rect?
    public var isCollapsed: Bool
    public var isOpen: Bool
    public var floatsOnTop: Bool
    public var isTranslucent: Bool

    public init(frame: Rect? = nil, isCollapsed: Bool = false, isOpen: Bool = true, floatsOnTop: Bool = false, isTranslucent: Bool = false) {
        self.frame = frame
        self.isCollapsed = isCollapsed
        self.isOpen = isOpen
        self.floatsOnTop = floatsOnTop
        self.isTranslucent = isTranslucent
    }

    /// Window alpha for the translucency option.
    public var alpha: Double { isTranslucent ? 0.82 : 1 }
}

/// Every sticky's layout on this device.
public struct LayoutState: Equatable, Sendable, Codable {
    public var version: Int = 1
    public var notes: [String: NoteLayout]

    public init(notes: [String: NoteLayout] = [:]) {
        self.notes = notes
    }

    public subscript(id: NoteID) -> NoteLayout? {
        get { notes[id.rawValue] }
        set { notes[id.rawValue] = newValue }
    }

    /// Drops layouts for notes that no longer exist.
    public mutating func prune(keeping ids: Set<NoteID>) {
        notes = notes.filter { ids.contains(NoteID($0.key)) }
    }
}
