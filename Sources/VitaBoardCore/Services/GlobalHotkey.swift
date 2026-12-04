import Carbon
import Foundation

@MainActor
public final class GlobalHotkeyManager {
    private static var activeCallback: (@MainActor () -> Void)?

    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?

    public init() {}

    public func registerDefaultHotkeys(onTrigger: @escaping @MainActor () -> Void) {
        unregister()
        Self.activeCallback = onTrigger

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let handler: EventHandlerUPP = { _, _, _ in
            Task { @MainActor in
                GlobalHotkeyManager.activeCallback?()
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            handler,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        // Primary shortcut: Option + Space (classic snappy Launchpad toggle, zero conflict with Spotlight Cmd+Space)
        register(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey), id: 1)
        // Secondary shortcut: Control + Option + L
        register(keyCode: UInt32(kVK_ANSI_L), modifiers: UInt32(controlKey | optionKey), id: 2)
        // Launchpad function key (F4 = keyCode 118, hardware Launchpad key = 131)
        register(keyCode: UInt32(kVK_F4), modifiers: 0, id: 3)
    }

    private func register(keyCode: UInt32, modifiers: UInt32, id: UInt32) {
        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x56495441) // 'VITA'
        hotKeyID.id = id

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
        }
    }

    public func unregister() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        Self.activeCallback = nil
    }
}
