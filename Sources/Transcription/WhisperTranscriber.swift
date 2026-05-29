import Foundation
import whisper

/// Errors thrown by ``WhisperTranscriber``.
enum WhisperError: LocalizedError {
    case modelNotFound(URL)
    case modelLoadFailed
    case inferenceFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .modelNotFound(let url):
            return "Whisper model not found at \(url.path). Run scripts/download-model.sh first."
        case .modelLoadFailed:
            return "Failed to load the Whisper model."
        case .inferenceFailed(let code):
            return "Whisper inference failed (code \(code))."
        }
    }
}

/// Thin Swift wrapper around the whisper.cpp C API.
///
/// Loads a ggml model once and reuses the context for every transcription.
/// All inference runs off the main thread (call ``transcribe(samples:)`` from a
/// background queue / Task).
final class WhisperTranscriber {

    /// Opaque pointer to the underlying `whisper_context`.
    private var context: OpaquePointer?

    /// Language hint, e.g. "en". Use "auto" to let whisper detect it.
    var language: String = "en"

    /// Number of threads used for inference. Defaults to the active core count.
    var threadCount: Int32 = Int32(max(1, ProcessInfo.processInfo.activeProcessorCount))

    /// Loads the ggml model located at `modelURL`.
    /// - Throws: ``WhisperError`` if the file is missing or fails to load.
    init(modelURL: URL) throws {
        guard FileManager.default.fileExists(atPath: modelURL.path) else {
            throw WhisperError.modelNotFound(modelURL)
        }

        var params = whisper_context_default_params()
        // Use the Apple GPU (Metal) when available for a big speed-up.
        params.use_gpu = true

        context = whisper_init_from_file_with_params(modelURL.path, params)
        guard context != nil else {
            throw WhisperError.modelLoadFailed
        }
    }

    deinit {
        if let context {
            whisper_free(context)
        }
    }

    /// Transcribes 16 kHz mono float samples into plain text.
    /// - Parameter samples: PCM samples produced by ``AudioRecorder``.
    /// - Returns: the concatenated transcription, trimmed of whitespace.
    func transcribe(samples: [Float]) throws -> String {
        guard let context else { throw WhisperError.modelLoadFailed }
        guard !samples.isEmpty else { return "" }

        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.n_threads = threadCount
        params.translate = false
        params.no_context = true
        params.single_segment = false
        params.suppress_blank = true
        // Keep whisper quiet; we don't want console spam in a GUI app.
        params.print_realtime = false
        params.print_progress = false
        params.print_timestamps = false
        params.print_special = false

        // `language` must stay alive for the duration of the whisper_full call.
        let result: Int32 = language.withCString { langPtr -> Int32 in
            params.language = langPtr
            return samples.withUnsafeBufferPointer { buffer in
                whisper_full(context, params, buffer.baseAddress, Int32(buffer.count))
            }
        }

        guard result == 0 else {
            throw WhisperError.inferenceFailed(result)
        }

        // Stitch the per-segment text back together.
        var text = ""
        let segmentCount = whisper_full_n_segments(context)
        for i in 0..<segmentCount {
            if let cString = whisper_full_get_segment_text(context, i) {
                text += String(cString: cString)
            }
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
