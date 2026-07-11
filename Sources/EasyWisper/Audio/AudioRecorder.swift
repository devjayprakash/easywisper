import Foundation
import AVFoundation

/// Captures microphone audio and delivers it as 16 kHz mono Float32 frames — the format
/// whisper.cpp expects. Downsampling happens on the fly via AVAudioConverter.
final class AudioRecorder {

    enum RecorderError: LocalizedError {
        case noInput
        case engineFailed(String)

        var errorDescription: String? {
            switch self {
            case .noInput: return "No audio input available."
            case .engineFailed(let m): return "Audio engine failed: \(m)"
            }
        }
    }

    private let engine = AVAudioEngine()
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    private var converter: AVAudioConverter?
    private var samples: [Float] = []
    private let samplesLock = NSLock()
    private var running = false

    /// Selected CoreAudio input device; nil means the system default.
    var inputDeviceID: AudioDeviceID?

    var isRecording: Bool { running }

    /// Seconds of audio captured so far (approx, at 16 kHz).
    var capturedSeconds: Double {
        samplesLock.lock(); defer { samplesLock.unlock() }
        return Double(samples.count) / 16_000.0
    }

    func start() throws {
        guard !running else { return }
        samples.removeAll(keepingCapacity: true)

        let input = engine.inputNode
        if let deviceID = inputDeviceID {
            try setInputDevice(deviceID, on: input)
        }

        let inputFormat = input.inputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw RecorderError.noInput
        }

        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw RecorderError.engineFailed("could not create converter")
        }
        self.converter = converter

        input.installTap(onBus: 0, bufferSize: 4_096, format: inputFormat) { [weak self] buffer, _ in
            self?.appendConverted(buffer)
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw RecorderError.engineFailed(error.localizedDescription)
        }
        running = true
    }

    /// Stops recording and returns the captured 16 kHz mono samples.
    @discardableResult
    func stop() -> [Float] {
        guard running else {
            samplesLock.lock(); defer { samplesLock.unlock() }
            return samples
        }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
        converter = nil
        samplesLock.lock(); defer { samplesLock.unlock() }
        return samples
    }

    // MARK: - Private

    private func appendConverted(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }

        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1_024
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var supplied = false
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { _, inputStatus in
            if supplied {
                inputStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            inputStatus.pointee = .haveData
            return buffer
        }

        guard status != .error, out.frameLength > 0, let channel = out.floatChannelData else { return }
        samplesLock.lock()
        samples.append(contentsOf: UnsafeBufferPointer(start: channel[0], count: Int(out.frameLength)))
        samplesLock.unlock()
    }

    private func setInputDevice(_ deviceID: AudioDeviceID, on node: AVAudioInputNode) throws {
        guard let audioUnit = node.audioUnit else { return }
        var device = deviceID
        let status = AudioUnitSetProperty(
            audioUnit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            0,
            &device,
            UInt32(MemoryLayout<AudioDeviceID>.size))
        if status != noErr {
            throw RecorderError.engineFailed("could not select input device (\(status))")
        }
    }
}
