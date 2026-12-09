import Foundation

/// The debounce timer behind autosave, injected so tests fire it by hand.
@MainActor
public protocol SaveTimer: AnyObject {
    /// (Re)starts the countdown; any earlier pending action is replaced.
    func restart(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void)
    func cancel()
}

/// The production timer: a cancellable main-queue work item.
@MainActor
public final class DispatchSaveTimer: SaveTimer {
    private var item: DispatchWorkItem?

    public init() {}

    public func restart(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        item?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { action() } }
        item = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    public func cancel() {
        item?.cancel()
        item = nil
    }
}
