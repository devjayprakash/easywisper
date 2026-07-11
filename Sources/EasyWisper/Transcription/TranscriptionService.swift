import Foundation
import SwiftWhisper

/// Wraps SwiftWhisper (whisper.cpp) to load a ggml model and transcribe 16 kHz mono frames.
actor TranscriptionService {

    enum ServiceError: LocalizedError {
        case noModel
        var errorDescription: String? {
            switch self {
            case .noModel: return "No transcription model is loaded."
            }
        }
    }

    private var whisper: Whisper?
    private(set) var loadedModelPath: String?

    var isModelLoaded: Bool { whisper != nil }

    func loadModel(at url: URL) {
        whisper = Whisper(fromFileURL: url)
        loadedModelPath = url.path
    }

    func unload() {
        whisper = nil
        loadedModelPath = nil
    }

    /// Transcribes captured audio. `language` is a WhisperLanguage raw value ("auto", "en", …).
    func transcribe(frames: [Float],
                    language: WhisperLanguage,
                    translateToEnglish: Bool) async throws -> String {
        guard let whisper else { throw ServiceError.noModel }

        let params = whisper.params
        params.language = language
        params.translate = translateToEnglish
        params.n_threads = Int32(max(1, ProcessInfo.processInfo.activeProcessorCount - 2))
        params.print_realtime = false
        params.print_progress = false
        params.print_timestamps = false
        params.suppress_blank = true

        let segments = try await whisper.transcribe(audioFrames: frames)
        return segments
            .map(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
