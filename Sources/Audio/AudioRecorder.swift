import AVFoundation
import Foundation

/// Captures microphone audio and exposes it as the format whisper.cpp expects:
/// 16 kHz, mono, 32-bit float PCM.
///
/// The microphone hardware almost never runs at 16 kHz natively (it's usually
/// 44.1 or 48 kHz), so we install a tap on the input node and down-sample each
/// buffer with an `AVAudioConverter` before appending it to `samples`.
final class AudioRecorder {

    /// Target format for whisper.cpp.
    static let targetSampleRate: Double = 16_000

    private let engine = AVAudioEngine()
    private var converter: AVAudioConverter?
    private let targetFormat: AVAudioFormat

    /// Accumulated 16 kHz mono float samples for the current recording.
    private(set) var samples: [Float] = []

    /// Guards `samples` because the tap callback runs on a realtime audio thread.
    private let lock = NSLock()

    private(set) var isRecording = false

    init() {
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Self.targetSampleRate,
            channels: 1,
            interleaved: false
        ) else {
            fatalError("Unable to create 16 kHz mono target audio format")
        }
        self.targetFormat = format
    }

    // MARK: - Recording lifecycle

    /// Begins capturing from the default input device.
    /// - Throws: any error raised while starting `AVAudioEngine`.
    func start() throws {
        guard !isRecording else { return }

        lock.lock()
        samples.removeAll(keepingCapacity: true)
        lock.unlock()

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)

        // Build a converter from the hardware format to our 16 kHz mono format.
        converter = AVAudioConverter(from: inputFormat, to: targetFormat)

        // Tap the input. bufferSize is a hint; the OS may hand us larger buffers.
        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.append(buffer)
        }

        engine.prepare()
        try engine.start()
        isRecording = true
    }

    /// Stops capturing and returns the full recording as 16 kHz mono float samples.
    @discardableResult
    func stop() -> [Float] {
        guard isRecording else { return capturedSamples() }

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        converter = nil
        isRecording = false

        return capturedSamples()
    }

    /// Duration of the audio captured so far, in seconds.
    var duration: TimeInterval {
        Double(capturedSamples().count) / Self.targetSampleRate
    }

    // MARK: - Private helpers

    private func capturedSamples() -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        return samples
    }

    /// Converts one input buffer to the target format and appends the floats.
    private func append(_ inputBuffer: AVAudioPCMBuffer) {
        guard let converter else { return }

        // Estimate capacity for the converted buffer based on the sample-rate ratio.
        let ratio = targetFormat.sampleRate / inputBuffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(inputBuffer.frameLength) * ratio) + 1024

        guard let outputBuffer = AVAudioPCMBuffer(
            pcmFormat: targetFormat,
            frameCapacity: capacity
        ) else { return }

        var fedInput = false
        var error: NSError?
        let status = converter.convert(to: outputBuffer, error: &error) { _, inputStatus in
            // Provide the input buffer exactly once per `convert` call.
            if fedInput {
                inputStatus.pointee = .noDataNow
                return nil
            }
            fedInput = true
            inputStatus.pointee = .haveData
            return inputBuffer
        }

        guard status != .error, error == nil,
              let channel = outputBuffer.floatChannelData?[0] else {
            return
        }

        let frameCount = Int(outputBuffer.frameLength)
        guard frameCount > 0 else { return }

        let newSamples = Array(UnsafeBufferPointer(start: channel, count: frameCount))

        lock.lock()
        samples.append(contentsOf: newSamples)
        lock.unlock()
    }
}
