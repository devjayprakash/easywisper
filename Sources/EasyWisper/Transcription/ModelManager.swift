import Foundation

/// Manages the on-disk catalog of whisper.cpp ggml models: what's available to download,
/// what's already local, and downloading with progress. Models come from the official
/// whisper.cpp Hugging Face repo.
@MainActor
final class ModelManager: ObservableObject {

    struct Model: Identifiable, Hashable {
        let id: String        // stable key, also the display order
        let name: String
        let filename: String
        let approxMB: Int
        let multilingual: Bool

        var downloadURL: URL {
            URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(filename)")!
        }

        /// Human-friendly size, e.g. "~142 MB" or "~1.5 GB".
        var sizeLabel: String {
            approxMB >= 1024 ? String(format: "~%.1f GB", Double(approxMB) / 1024.0) : "~\(approxMB) MB"
        }
    }

    static let catalog: [Model] = [
        // English-only
        Model(id: "tiny.en",   name: "Tiny (English)",   filename: "ggml-tiny.en.bin",   approxMB: 75,   multilingual: false),
        Model(id: "base.en",   name: "Base (English)",   filename: "ggml-base.en.bin",   approxMB: 142,  multilingual: false),
        Model(id: "small.en",  name: "Small (English)",  filename: "ggml-small.en.bin",  approxMB: 466,  multilingual: false),
        Model(id: "medium.en", name: "Medium (English)", filename: "ggml-medium.en.bin", approxMB: 1462, multilingual: false),
        // Multilingual
        Model(id: "base",           name: "Base (Multilingual)",       filename: "ggml-base.bin",            approxMB: 142,  multilingual: true),
        Model(id: "small",          name: "Small (Multilingual)",      filename: "ggml-small.bin",           approxMB: 466,  multilingual: true),
        Model(id: "medium",         name: "Medium (Multilingual)",     filename: "ggml-medium.bin",          approxMB: 1462, multilingual: true),
        Model(id: "large-v3-turbo", name: "Large v3 Turbo (fast)",     filename: "ggml-large-v3-turbo.bin",  approxMB: 1549, multilingual: true),
        Model(id: "large-v3",       name: "Large v3 (most accurate)",  filename: "ggml-large-v3.bin",        approxMB: 2951, multilingual: true),
    ]

    @Published private(set) var downloadedIDs: Set<String> = []
    @Published private(set) var downloadProgress: [String: Double] = [:]  // id -> 0...1
    @Published var lastError: String?

    let modelsDirectory: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        modelsDirectory = support.appendingPathComponent("EasyWisper/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        refresh()
    }

    func model(withID id: String) -> Model? {
        Self.catalog.first { $0.id == id }
    }

    func localURL(for model: Model) -> URL {
        modelsDirectory.appendingPathComponent(model.filename)
    }

    func isDownloaded(_ model: Model) -> Bool {
        FileManager.default.fileExists(atPath: localURL(for: model).path)
    }

    func isDownloading(_ model: Model) -> Bool {
        downloadProgress[model.id] != nil
    }

    func refresh() {
        downloadedIDs = Set(Self.catalog.filter { isDownloaded($0) }.map(\.id))
    }

    func delete(_ model: Model) {
        try? FileManager.default.removeItem(at: localURL(for: model))
        refresh()
    }

    func download(_ model: Model) async {
        guard downloadProgress[model.id] == nil else { return }
        downloadProgress[model.id] = 0
        lastError = nil

        let downloader = FileDownloader()
        do {
            let tempURL = try await downloader.download(from: model.downloadURL) { [weak self] fraction in
                Task { @MainActor in self?.downloadProgress[model.id] = fraction }
            }
            let destination = localURL(for: model)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: tempURL, to: destination)

            downloadProgress[model.id] = nil
            refresh()
        } catch {
            downloadProgress[model.id] = nil
            lastError = "Download failed: \(error.localizedDescription)"
        }
    }
}

/// Delegate-based file downloader that reports progress and returns a temp file URL.
private final class FileDownloader: NSObject, URLSessionDownloadDelegate {
    private var progressHandler: ((Double) -> Void)?
    private var continuation: CheckedContinuation<URL, Error>?
    private var session: URLSession?

    func download(from url: URL, progress: @escaping (Double) -> Void) async throws -> URL {
        progressHandler = progress
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        self.session = session
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        progressHandler?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // Must move the file out of the temporary location synchronously, before returning.
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.moveItem(at: location, to: dest)
            continuation?.resume(returning: dest)
        } catch {
            continuation?.resume(throwing: error)
        }
        continuation = nil
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: error)
            continuation = nil
            session.finishTasksAndInvalidate()
        }
    }
}
