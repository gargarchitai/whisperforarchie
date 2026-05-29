import Carbon.HIToolbox
import Foundation

/// Registers a single system-wide hotkey and reports press / release so we can
/// implement "hold-to-talk": you hold the chord to record, release to transcribe.
///
/// Uses the Carbon `RegisterEventHotKey` API. Unlike `NSEvent` global monitors,
/// this does NOT require Accessibility permission just to *detect* the hotkey,
/// and it reliably delivers both key-down and key-up.
final class HotKeyManager {

    /// Called on the main thread when the hotkey is pressed down.
    var onKeyDown: (() -> Void)?
    /// Called on the main thread when the hotkey is released.
    var onKeyUp: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?

    /// Default chord: Option + Space. Change via ``register(keyCode:modifiers:)``.
    /// `kVK_Space` is the virtual key code for the space bar.
    func registerDefault() {
        register(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))
    }

    /// Registers (or re-registers) the global hotkey.
    /// - Parameters:
    ///   - keyCode: a virtual key code (see `Carbon.HIToolbox` `kVK_*`).
    ///   - modifiers: Carbon modifier mask (`optionKey`, `cmdKey`, `controlKey`, `shiftKey`).
    func register(keyCode: UInt32, modifiers: UInt32) {
        unregister()

        installHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: 1)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRef = ref
        } else {
            NSLog("VoiceFlow: RegisterEventHotKey failed with status \(status)")
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    deinit {
        unregister()
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }

    // MARK: - Private

    /// A four-char-code identifying our hotkey ('VFlo').
    private static let signature: OSType = {
        let chars = "VFlo".utf8.prefix(4)
        return chars.reduce(0) { ($0 << 8) + OSType($1) }
    }()

    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }

        var eventSpecs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyReleased))
        ]

        // Pass an unretained pointer to self into the C callback.
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let eventRef, let userData else { return noErr }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                let kind = GetEventKind(eventRef)
                DispatchQueue.main.async {
                    if kind == UInt32(kEventHotKeyPressed) {
                        manager.onKeyDown?()
                    } else if kind == UInt32(kEventHotKeyReleased) {
                        manager.onKeyUp?()
                    }
                }
                return noErr
            },
            2,
            &eventSpecs,
            selfPtr,
            &eventHandler
        )
    }
}
