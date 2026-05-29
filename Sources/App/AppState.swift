import AppKit
import Combine
import Foundation

/// High-level state of the app, surfaced in the menu-bar UI.
enum AppStatus: Equatable {
    case loadingModel
    case needsModel        // model file is missing on disk
    case idle              // ready, waiting for the hotkey
    case recording
    case transcribing
    case error(String)
}

/// The brain of VoiceFlow. Owns every subsystem and runs the
/// record → transcribe → clean → insert pipeline.
@MainActor
final class AppState: ObservableObject {

    // MARK: Published UI state
    @Published private(set) var status: AppStatus = .loadingModel
    @Published private(set) var lastTranscript: String = ""
    @Published private(set) var microphoneGranted = false
    @Published private(set) var accessibilityGranted = false

    /// User setting: whether to run the on-device LLM polish step.
    @Published var cleanupEnabled = true {
        didSet { cleaner.useLLMWhenAvailable = cleanupEnabled }
    }

    // MARK: Subsystems
    private let recorder = AudioRecorder()
    private let cleaner = TextCleaner()
    private let hotKey = HotKeyManager()
    private var transcriber: WhisperTranscriber?

    /// Ignore accidental sub-300ms taps of the hotkey.
    private let minimumDuration: TimeInterval = 0.3

    // MARK: - Model location

    /// ~/Library/Application Support/VoiceFlow/models
    static var modelDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("VoiceFlow/models", isDirectory: true)
    }

    /// Default model file produced by scripts/download-model.sh.
    static var defaultModelURL: URL {
        modelDirectory.appendingPathComponent("ggml-base.en.bin")
    }

    // MARK: - Lifecycle

    /// Call once at launch: request permissions, load the model, arm the hotkey.
    func bootstrap() {
        cleaner.useLLMWhenAvailable = cleanupEnabled

        hotKey.onKeyDown = { [weak self] in self?.beginRecording() }
        hotKey.onKeyUp = { [weak self] in self?.endRecordingAndProcess() }
        hotKey.registerDefault()

        accessibilityGranted = Permissions.accessibilityTrusted

        Task {
            microphoneGranted = await Permissions.requestMicrophone()
            await loadModel()
        }
    }

    /// Loads the Whisper model off the main thread.
    func loadModel() async {
        let url = Self.defaultModelURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            status = .needsModel
            return
        }

        status = .loadingModel
        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                try WhisperTranscriber(modelURL: url)
            }.value
            transcriber = loaded
            status = .idle
        } catch {
            status = .error(error.localizedDescription)
        }
    }

    /// Re-check Accessibility permission (e.g. after the user grants it).
    func refreshAccessibility() {
        accessibilityGranted = Permissions.accessibilityTrusted
    }

    // MARK: - Recording pipeline

    private func beginRecording() {
        guard transcriber != nil else { return }
        guard status == .idle else { return }
        guard microphoneGranted else {
            status = .error("Microphone permission denied")
            return
        }

        do {
            try recorder.start()
            status = .recording
        } catch {
            status = .error("Couldn't start recording: \(error.localizedDescription)")
        }
    }

    private func endRecordingAndProcess() {
        guard status == .recording else { return }
        let samples = recorder.stop()

        guard recorder.duration >= minimumDuration, !samples.isEmpty else {
            status = .idle
            return
        }

        status = .transcribing
        Task { await process(samples: samples) }
    }

    private func process(samples: [Float]) async {
        guard let transcriber else {
            status = .needsModel
            return
        }

        do {
            let raw = try await transcribe(samples, using: transcriber)
            let cleaned = await cleaner.clean(raw)

            guard !cleaned.isEmpty else {
                status = .idle
                return
            }

            lastTranscript = cleaned
            if accessibilityGranted {
                TextInserter.insert(cleaned)
            } else {
                // No paste permission yet — at least leave it on the clipboard.
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(cleaned, forType: .string)
            }
            status = .idle
        } catch {
            status = .error(error.localizedDescription)
        }
    }

    /// Runs the (blocking) whisper inference on a background queue.
    private func transcribe(_ samples: [Float], using transcriber: WhisperTranscriber) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    continuation.resume(returning: try transcriber.transcribe(samples: samples))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
