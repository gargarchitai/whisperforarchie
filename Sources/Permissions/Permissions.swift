import AVFoundation
import AppKit
import ApplicationServices

/// Helpers for the two OS permissions VoiceFlow needs:
///   * Microphone  — to record your voice.
///   * Accessibility — to paste the result into other apps.
enum Permissions {

    // MARK: - Microphone

    static var microphoneAuthorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Requests microphone access (shows the system prompt on first call).
    static func requestMicrophone() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        default:
            return false
        }
    }

    // MARK: - Accessibility

    /// True once the user has granted Accessibility permission to this app.
    static var accessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Triggers the system prompt that deep-links to the Accessibility settings.
    @discardableResult
    static func promptForAccessibility() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Opens System Settings directly at the Accessibility pane.
    static func openAccessibilitySettings() {
        let urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}
