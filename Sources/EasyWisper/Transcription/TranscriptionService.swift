import Foundation
import CWhisper

/// Wraps the whisper.cpp C API (Metal-enabled build) to load a ggml model and transcribe
/// 16 kHz mono frames. GPU (Metal) is requested via `use_gpu` and used automatically when
/// available on Apple Silicon.
actor TranscriptionService {

    enum ServiceError: LocalizedError {
        case noModel
        case initFailed
        case failed(Int32)

        var errorDescription: String? {
            switch self {
            case .noModel: return "No transcription model is loaded."
            case .initFailed: return "Failed to load the model file."
            case .failed(let code): return "Transcription failed (code \(code))."
            }
        }
    }

    private var ctx: OpaquePointer?
    private(set) var loadedModelPath: String?
    private(set) var usingGPU = false

    var isModelLoaded: Bool { ctx != nil }

    func loadModel(at url: URL) throws {
        unload()

        var cparams = whisper_context_default_params()
        cparams.use_gpu = true
        cparams.flash_attn = false

        let newCtx = url.path.withCString { path in
            whisper_init_from_file_with_params(path, cparams)
        }
        guard let newCtx else { throw ServiceError.initFailed }

        ctx = newCtx
        loadedModelPath = url.path
        usingGPU = cparams.use_gpu
    }

    func unload() {
        if let ctx { whisper_free(ctx) }
        ctx = nil
        loadedModelPath = nil
        usingGPU = false
    }

    /// Transcribes captured audio. `languageCode` is an ISO code or "auto".
    func transcribe(frames: [Float],
                    languageCode: String,
                    translateToEnglish: Bool) throws -> String {
        guard let ctx else { throw ServiceError.noModel }

        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.n_threads = Int32(max(1, ProcessInfo.processInfo.activeProcessorCount - 2))
        params.translate = translateToEnglish
        params.no_context = true
        params.single_segment = false
        params.print_progress = false
        params.print_realtime = false
        params.print_timestamps = false
        params.no_timestamps = true
        params.suppress_blank = true

        // `params.language` must stay valid for the duration of the whisper_full call.
        let result: Int32 = languageCode.withCString { langPtr in
            params.language = langPtr
            return frames.withUnsafeBufferPointer { buffer in
                whisper_full(ctx, params, buffer.baseAddress, Int32(buffer.count))
            }
        }
        guard result == 0 else { throw ServiceError.failed(result) }

        let count = whisper_full_n_segments(ctx)
        var text = ""
        for i in 0..<count {
            if let cString = whisper_full_get_segment_text(ctx, i) {
                text += String(cString: cString)
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
