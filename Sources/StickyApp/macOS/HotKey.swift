#if os(macOS)
import Carbon.HIToolbox
import Foundation

/// The global New Sticky hotkey ⌃⌥⌘N (decision D18), registered with Carbon's
/// `RegisterEventHotKey`, which needs no Accessibility permission.
@MainActor
final class HotKey {
    /// Carbon calls a C function; it reaches the action through this one registered instance.
    private nonisolated(unsafe) static var current: HotKey?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: () -> Void

    /// - Parameters:
    ///   - keyCode: a virtual key code (`kVK_ANSI_N`).
    ///   - modifiers: Carbon modifier flags (`controlKey | optionKey | cmdKey`).
    init?(keyCode: UInt32 = UInt32(kVK_ANSI_N), modifiers: UInt32 = UInt32(controlKey | optionKey | cmdKey), action: @escaping () -> Void) {
        self.action = action
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { HotKey.current?.action() }
            }
            return noErr
        }, 1, &eventType, nil, &handlerRef)
        guard status == noErr else { return nil }
        let id = EventHotKeyID(signature: OSType(0x4453_5459), id: 1) // "DSTY"
        let registered = RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        guard registered == noErr else {
            if let handlerRef { RemoveEventHandler(handlerRef) }
            return nil
        }
        HotKey.current = self
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        hotKeyRef = nil
        handlerRef = nil
        if HotKey.current === self { HotKey.current = nil }
    }
}
#endif
