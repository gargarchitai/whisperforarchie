import AppKit
import Carbon.HIToolbox

/// Inserts text into whatever application currently has keyboard focus.
///
/// Strategy: put the text on the pasteboard, synthesize a ⌘V keystroke with
/// `CGEvent`, then restore the user's previous clipboard contents. This is the
/// same approach used by most dictation utilities and works in virtually every
/// app (unlike the Accessibility "set value" API, which many apps ignore).
///
/// Requires **Accessibility** permission (System Settings → Privacy & Security →
/// Accessibility) so the synthesized keystroke is delivered to other apps.
enum TextInserter {

    /// Pastes `text` into the frontmost app at the current cursor position.
    static func insert(_ text: String) {
        guard !text.isEmpty else { return }

        let pasteboard = NSPasteboard.general

        // Preserve whatever the user had on the clipboard.
        let previousItems = pasteboard.pasteboardItems?.compactMap { item -> NSPasteboardItem? in
            let copy = NSPasteboardItem()
            var copiedSomething = false
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                    copiedSomething = true
                }
            }
            return copiedSomething ? copy : nil
        }

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        sendPasteKeystroke()

        // Restore the previous clipboard shortly after the paste has happened.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            pasteboard.clearContents()
            if let previousItems, !previousItems.isEmpty {
                pasteboard.writeObjects(previousItems)
            }
        }
    }

    /// Synthesizes a Command-V key down/up pair.
    private static func sendPasteKeystroke() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKeyCode = CGKeyCode(kVK_ANSI_V)

        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        keyDown?.flags = .maskCommand

        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        keyUp?.flags = .maskCommand

        keyDown?.post(tap: .cgAnnotatedSessionEventTap)
        keyUp?.post(tap: .cgAnnotatedSessionEventTap)
    }
}
