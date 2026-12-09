/// Show/Hide All Stickies (decision D18). Pure state: the shell asks what to do and applies it.
///
/// "Hide All" hides every visible sticky and remembers which; "Show All" shows exactly those again
/// (skipping any closed or deleted meanwhile). With nothing remembered, Show All shows every open
/// sticky. Opening or creating a sticky while hidden ends the hidden state for that sticky only.
public struct VisibilityToggle: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case hide([NoteID])
        case show([NoteID])
        case none
    }

    public private(set) var hiddenByToggle: [NoteID] = []

    public init() {}

    public var isHidingAll: Bool { hiddenByToggle.isEmpty == false }

    /// - Parameters:
    ///   - visible: stickies on screen now.
    ///   - open: every sticky that is open (visible or hidden).
    public mutating func toggle(visible: [NoteID], open: [NoteID]) -> Action {
        if visible.isEmpty == false {
            // hiding again (after showing one sticky meanwhile) adds to what Show All brings back
            for id in visible where hiddenByToggle.contains(id) == false { hiddenByToggle.append(id) }
            return .hide(visible)
        }
        let openSet = Set(open)
        let toShow = isHidingAll ? hiddenByToggle.filter { openSet.contains($0) } : open
        hiddenByToggle = []
        return toShow.isEmpty ? .none : .show(toShow)
    }

    /// A sticky was shown some other way (opened, created): it is no longer hidden by the toggle.
    public mutating func didShow(_ id: NoteID) {
        hiddenByToggle.removeAll { $0 == id }
    }
}
