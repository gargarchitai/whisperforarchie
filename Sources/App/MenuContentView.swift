import SwiftUI

/// The dropdown shown when you click the menu-bar icon.
struct MenuContentView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            Divider()

            permissionsSection

            if !state.lastTranscript.isEmpty {
                Divider()
                lastTranscriptSection
            }

            Divider()

            Toggle("Clean up with on-device AI", isOn: $state.cleanupEnabled)
                .toggleStyle(.checkbox)
                .font(.callout)

            Text("Hold ⌥ Space to dictate, release to insert.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Button("Quit VoiceFlow") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(14)
        .frame(width: 300)
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: state.menuBarSymbolName)
                .font(.title3)
                .foregroundStyle(state.statusTint)
            VStack(alignment: .leading, spacing: 1) {
                Text("VoiceFlow")
                    .font(.headline)
                Text(state.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var permissionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            permissionRow(
                label: "Microphone",
                granted: state.microphoneGranted,
                action: nil
            )
            permissionRow(
                label: "Accessibility (auto-paste)",
                granted: state.accessibilityGranted,
                action: {
                    Permissions.promptForAccessibility()
                    Permissions.openAccessibilitySettings()
                }
            )
            if !state.accessibilityGranted {
                Text("Without Accessibility, text is copied to the clipboard instead of pasted.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Button("Re-check permission") { state.refreshAccessibility() }
                    .font(.caption)
            }
        }
    }

    private func permissionRow(label: String, granted: Bool, action: (() -> Void)?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? .green : .orange)
            Text(label)
                .font(.callout)
            Spacer()
            if !granted, let action {
                Button("Grant", action: action)
                    .font(.caption)
            }
        }
    }

    private var lastTranscriptSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Last result")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(state.lastTranscript)
                .font(.callout)
                .textSelection(.enabled)
                .lineLimit(4)
        }
    }
}

// MARK: - Display helpers

extension AppState {
    var menuBarSymbolName: String {
        switch status {
        case .recording:    return "mic.fill"
        case .transcribing: return "waveform"
        case .loadingModel: return "hourglass"
        case .needsModel:   return "exclamationmark.triangle.fill"
        case .error:        return "xmark.octagon.fill"
        case .idle:         return "mic"
        }
    }

    var statusText: String {
        switch status {
        case .loadingModel: return "Loading model…"
        case .needsModel:   return "Model missing — run download script"
        case .idle:         return "Ready"
        case .recording:    return "Listening…"
        case .transcribing: return "Transcribing…"
        case .error(let message): return "Error: \(message)"
        }
    }

    var statusTint: Color {
        switch status {
        case .recording:    return .red
        case .transcribing: return .blue
        case .needsModel, .error: return .orange
        default:            return .primary
        }
    }
}
